// Offline release tool. Keep it outside the distributed application.
// Only the public verification key, signature and signed feed leave this process.
import Foundation
import Security
import CryptoKit

func stop(_ text: String) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(1)
}
let args = CommandLine.arguments
guard args.count >= 3, ["init", "archive", "feed"].contains(args[1]),
      args[2].range(of: #"^[a-zA-Z0-9.-]+$"#, options: .regularExpression) != nil else {
    stop("Usage: release-signer init bundleID | archive|feed bundleID publicKey path")
}
let account = args[2]
let search: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "vn.nahtsoft.release.ed25519.v1",
    kSecAttrAccount as String: account
]
typealias Key = Curve25519.Signing.PrivateKey
if args[1] == "init" {
    let key = Key()
    var record = search
    record[kSecAttrLabel as String] = "NahtSoft release signing (\(account))"
    record[kSecValueData as String] = key.rawRepresentation
    let result = SecItemAdd(record as CFDictionary, nil)
    guard result == errSecSuccess else { stop("Keychain creation failed (\(result)). Existing keys are never replaced.") }
    print(key.publicKey.rawRepresentation.base64EncodedString())
    exit(0)
}
guard args.count == 5 else { stop("Missing public key or file") }
var query = search
// The existing release key stays under its original Keychain account.
// The signed appcast must still name the current bundle.
if account == "vip.melab.nahtsoft.paint" {
    query[kSecAttrAccount as String] = "com.levie.NathPaint"
}
query[kSecReturnData as String] = true
var stored: CFTypeRef?
let result = SecItemCopyMatching(query as CFDictionary, &stored)
guard result == errSecSuccess, let keyBytes = stored as? Data else { stop("Keychain read failed (\(result))") }
let key = try Key(rawRepresentation: keyBytes)
let expected = try String(contentsOfFile: args[3], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
guard key.publicKey.rawRepresentation.base64EncodedString() == expected else { stop("The release key does not match this app.") }
let url = URL(fileURLWithPath: args[4])
let data = try Data(contentsOf: url)
let signature = try key.signature(for: data).base64EncodedString()
if args[1] == "archive" {
    guard url.pathExtension == "zip", data.starts(with: [0x50, 0x4b, 0x03, 0x04]) else { stop("Expected a ZIP file") }
    print(signature)
} else {
    guard url.lastPathComponent == "appcast.xml", data.range(of: Data("<!-- sparkle-signatures:".utf8)) == nil,
          data.range(of: Data("<sparkle:bundleIdentifier>\(account)</sparkle:bundleIdentifier>".utf8)) != nil else {
        stop("Expected an unsigned appcast for this app")
    }
    // Sparkle 2 signed feed format. All bytes preceding this block are signed.
    let block = "<!-- sparkle-signatures:\nedSignature: \(signature)\nlength: \(data.count)\n-->\n"
    try (data + Data(block.utf8)).write(to: url, options: .atomic)
}
