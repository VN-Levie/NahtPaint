import Foundation
import PaintCore

enum LegacyPreferences {
    private static let migrated = "NahtPaintMigratedLegacyPreferencesV1"

    static func migrateIfNeeded() {
        guard Bundle.main.bundleIdentifier == RunningPaintInstance.productGroup else { return }
        migrate(defaults: .standard, from: RunningPaintInstance.legacyGroup, to: RunningPaintInstance.productGroup)
    }

    /// Read only explicit preferences. Registered defaults and global settings
    /// must not suppress an old preference (especially an update opt-out).
    static func migrate(defaults: UserDefaults, from source: String, to destination: String) {
        let existing = defaults.persistentDomain(forName: destination) ?? [:]
        guard flag(existing[migrated]) != true, flag(existing["MeLabImportedV1"]) != true else { return }
        let legacy = defaults.persistentDomain(forName: source) ?? [:]
        for (key, value) in legacy where existing[key] == nil {
            if let validated = validated(key, value) {
                defaults.set(validated, forKey: key)
            }
        }
        // Last write, so an interrupted migration can fill any remaining gaps.
        defaults.set(true, forKey: migrated)
    }

    private static func flag(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    private static func validated(_ key: String, _ value: Any) -> Any? {
        switch key {
        case "fitViewAfterPasting", "optimizeScreenshots", "clearCanvasOnCloseOrQuit",
             "didChooseCanvasCloseBehavior", "SUEnableAutomaticChecks":
            return flag(value)
        default: break
        }
        guard let text = value as? String else { return nil }
        switch key {
        case "appTheme": return AppTheme(rawValue: text)?.rawValue
        case "appLanguage": return AppLanguage(rawValue: text)?.rawValue
        case "appVisibility": return AppVisibility(rawValue: text)?.rawValue
        case "quickOpen":
            if text == "doubleClick" { return QuickOpenMode.menuOnly.rawValue }
            return QuickOpenMode(rawValue: text)?.rawValue
        case "imagePasteMode": return ImagePasteMode(rawValue: text)?.rawValue
        case "NSWindow Frame NathPaint.Editor":
            let fields = text.split(whereSeparator: \.isWhitespace)
            guard fields.count == 8, fields.allSatisfy({ Int32($0) != nil }),
                  (Int32(fields[2]) ?? 0) > 0, (Int32(fields[3]) ?? 0) > 0 else { return nil }
            return text
        default: return nil
        }
    }
}
