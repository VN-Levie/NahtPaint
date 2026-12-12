import Foundation
import CryptoKit

// Validate both GitHub assets against the committed public key, offline.
// No signing key or installed application is needed.
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 4 else { fail("Usage: verify-update.swift public-key appcast.xml archive.zip") }
let paths = CommandLine.arguments.dropFirst().map { URL(fileURLWithPath: $0) }
guard let raw = Data(base64Encoded: try String(contentsOf: paths[0], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)) else { fail("Invalid public key") }
let key = try Curve25519.Signing.PublicKey(rawRepresentation: raw)
let xml = try Data(contentsOf: paths[1])
let zip = try Data(contentsOf: paths[2], options: .mappedIfSafe)
guard let signatureBlock = xml.range(of: Data("<!-- sparkle-signatures:\n".utf8), options: .backwards) else { fail("Missing feed signature") }
let feed = xml[..<signatureBlock.lowerBound]
let lines = String(decoding: xml[signatureBlock.upperBound...], as: UTF8.self).split(separator: "\n")
guard lines.count == 3, lines[0].hasPrefix("edSignature: "), lines[1] == "length: \(feed.count)", lines[2] == "-->",
      let signature = Data(base64Encoded: String(lines[0].dropFirst("edSignature: ".count))),
      key.isValidSignature(signature, for: feed) else { fail("Invalid feed signature") }
let document = try XMLDocument(data: feed, options: [.nodeLoadExternalEntitiesNever])
let items = try document.nodes(forXPath: "/rss/channel/item")
guard items.count == 1, let item = items.first as? XMLElement,
      let enclosure = item.elements(forName: "enclosure").first,
      let archiveURL = enclosure.attribute(forName: "url")?.stringValue,
      let version = item.elements(forLocalName: "shortVersionString", uri: "http://www.andymatuschak.org/xml-namespaces/sparkle").first?.stringValue,
      let archiveSignature = enclosure.attribute(forLocalName: "edSignature", uri: "http://www.andymatuschak.org/xml-namespaces/sparkle")?.stringValue,
      let archiveData = Data(base64Encoded: archiveSignature),
      enclosure.attribute(forName: "length")?.stringValue == String(zip.count),
      key.isValidSignature(archiveData, for: zip) else { fail("Invalid archive or enclosure") }
let name = paths[2].lastPathComponent
let app = name.prefix { $0 != "-" }
guard archiveURL == "https://github.com/VN-Levie/\(app)/releases/download/v\(version)/\(name)" else { fail("Unexpected release URL") }
print("Verified signed feed and archive for \(app) \(version)")
