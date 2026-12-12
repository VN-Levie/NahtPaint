import AppKit
import Sparkle
import PaintCore

/// One updater for the lifetime of the primary app, independent of its windows.
@MainActor
final class AppUpdates: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController!
    var canRelaunch: () -> Bool = { true }
    private(set) var relaunching = false

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }

    var canCheck: Bool { controller.updater.canCheckForUpdates }

    var automatic: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    @objc func check() {
        guard canCheck else { return }
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    @objc func toggleAutomatic(_ sender: NSMenuItem) {
        automatic.toggle()
        sender.state = automatic ? .on : .off
    }

    func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool { canRelaunch() }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) { relaunching = true }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) { relaunching = false }
}

extension AppUpdates: NSMenuItemValidation {
    func addCommands(to menu: NSMenu) {
        let checkItem = menu.addItem(withTitle: L10n.tr("Check for Updates…"), action: #selector(check), keyEquivalent: "")
        checkItem.target = self
        let automaticItem = menu.addItem(withTitle: L10n.tr("Check Automatically"), action: #selector(toggleAutomatic(_:)), keyEquivalent: "")
        automaticItem.target = self
        automaticItem.state = automatic ? .on : .off
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(check) { return canCheck }
        item.state = automatic ? .on : .off
        return true
    }
}
