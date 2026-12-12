import AppKit
import SwiftUI
import UniformTypeIdentifiers
import Combine
import PaintCore

@MainActor
final class AppController: NSObject, ObservableObject, NSWindowDelegate {
    static var shared: AppController { EditorWorkspace.shared.activeController }
    weak var workspace: EditorWorkspace?
    var documentNumber = 1
    var displayName: String {
        fileURL?.lastPathComponent ?? (documentNumber == 1 ? L10n.tr("Untitled") : "\(L10n.tr("Untitled")) \(documentNumber)")
    }
    let engine = PaintEngine()
    @Published var fileURL: URL?
    @Published var resizePresented = false
    @Published var scaleOnResize = true
    @Published private(set) var editorVisible = false
    private(set) var window: NSWindow?
    private static var preferencesWindow: NSWindow?
    private var systemLocaleObservation: AnyCancellable?
    private var observation: AnyCancellable?
    private var languageObservation: AnyCancellable?
    private var pasteOptionsObservation: AnyCancellable?
    private var visibilityObservation: AnyCancellable?

    override init() {
        super.init()
        pasteOptionsObservation = Publishers.CombineLatest3(AppPreferences.shared.$imagePasteMode, AppPreferences.shared.$fitViewAfterPasting,
                                                            AppPreferences.shared.$optimizeScreenshots)
            .sink { [weak self] mode, fitView, optimize in
                self?.engine.imagePasteMode = mode
                self?.engine.fitViewAfterPasting = fitView
                self?.engine.optimizeScreenshots = optimize
            }
        languageObservation = AppPreferences.shared.$language.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.engine.finishEditing()
                self.engine.refreshLanguage()
                self.syncTitle()
                Self.preferencesWindow?.title = "NahtPaint — " + L10n.tr("Settings…")
                self.objectWillChange.send()
            }
        }
        systemLocaleObservation = NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification).sink { [weak self] _ in
            DispatchQueue.main.async {
                guard AppPreferences.shared.language == .system, let self else { return }
                AppPreferences.shared.objectWillChange.send()
                self.engine.refreshLanguage(); self.syncTitle()
                Self.preferencesWindow?.title = "NahtPaint — " + L10n.tr("Settings…")
            }
        }
        observation = engine.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncTitle(); self?.objectWillChange.send() }
        }
        visibilityObservation = Publishers.Merge(
            NotificationCenter.default.publisher(for: NSApplication.didHideNotification),
            NotificationCenter.default.publisher(for: NSApplication.didUnhideNotification)
        ).sink { [weak self] _ in
            DispatchQueue.main.async { self?.refreshEditorVisibility() }
        }
    }

    func attach(_ window: NSWindow) {
        self.window = window
        window.delegate = self
        window.isReleasedWhenClosed = false
        // Preserve the saved window geometry from releases before the display-name correction.
        if documentNumber == 1 { window.setFrameAutosaveName("NathPaint.Editor") }
        window.isExcludedFromWindowsMenu = false
        syncTitle()
    }
    private func syncTitle() {
        window?.title = "\(displayName) — NahtPaint"
        window?.isDocumentEdited = engine.isDirty
        window?.representedURL = fileURL
    }
    func showWindow() {
        workspace?.onExplicitOpen?()
        if window == nil {
            let editor = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1160, height: 820),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            editor.contentViewController = NSHostingController(rootView: EditorRootView(controller: self))
            editor.contentMinSize = NSSize(width: 760, height: 540)
            editor.isRestorable = false
            editor.identifier = NSUserInterfaceItemIdentifier("editor")
            editor.center()
            attach(editor)
        }
        NSApp.activate(ignoringOtherApps: true)
        workspace?.activate(self)
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
        refreshEditorVisibility()
    }
    func windowDidBecomeKey(_ notification: Notification) { workspace?.activate(self) }
    func windowDidMiniaturize(_ notification: Notification) { refreshEditorVisibility() }
    func windowDidDeminiaturize(_ notification: Notification) { refreshEditorVisibility() }
    private func refreshEditorVisibility() {
        let visible = window?.isVisible == true && window?.isMiniaturized == false && !NSApp.isHidden
        guard visible != editorVisible else { return }
        editorVisible = visible
    }
    func showPreferences() {
        workspace?.onExplicitOpen?()
        LoginItemController.shared.refresh()
        NSApp.activate(ignoringOtherApps: true)
        if Self.preferencesWindow == nil {
            let host = NSHostingController(rootView: PreferencesView())
            let settings = NSWindow(contentViewController: host)
            settings.styleMask = [.titled, .closable]
            settings.isReleasedWhenClosed = false
            settings.title = "NahtPaint — " + L10n.tr("Settings…")
            settings.center()
            Self.preferencesWindow = settings
        }
        Self.preferencesWindow?.makeKeyAndOrderFront(nil)
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // Keep the document and window alive while the app lives in the menu bar.
        engine.finishEditing()
        if AppPreferences.shared.clearCanvasOnCloseOrQuit { clearCanvas() }
        sender.orderOut(nil)
        refreshEditorVisibility()
        return false
    }
    func clearCanvas() {
        engine.newCanvas(width: 960, height: 640)
        engine.zoom = 1
        fileURL = nil
        syncTitle()
    }
    func presentInitialCanvasChoiceIfNeeded() {
        guard AppPreferences.shared.needsInitialCanvasChoice else { return }
        showWindow()
        let alert = NSAlert()
        alert.messageText = L10n.tr("What should happen when you close NahtPaint?")
        alert.informativeText = L10n.tr("Keep canvas: closing the window keeps your work; quitting asks to save. Clear automatically: closing the window or quitting discards unsaved work. You can change this in Settings.")
        alert.addButton(withTitle: L10n.tr("Keep canvas"))
        alert.addButton(withTitle: L10n.tr("Clear automatically"))
        AppPreferences.shared.clearCanvasOnCloseOrQuit = alert.runModal() == .alertSecondButtonReturn
    }
    private var textEditor: NSTextView? {
        guard NSApp.keyWindow === window,
              let text = window?.firstResponder as? NSTextView, text.isEditable else { return nil }
        return text
    }
    func deleteCanvasSelection() -> Bool {
        // Leave native text/IME deletion to NSTextView; only consume canvas deletion.
        guard textEditor == nil, engine.hasSelection else { return false }
        engine.deleteSelection()
        return true
    }
    func copy() { if let text = textEditor { text.copy(nil) } else { engine.copyToClipboard() } }
    func copyAll() { engine.finishEditing(); engine.copyToClipboard(entireCanvas: true) }
    func cut() { if let text = textEditor { text.cut(nil) } else { engine.cutToClipboard() } }
    func paste() { if let text = textEditor { text.paste(nil) } else { engine.pasteFromClipboard() } }
    func selectAll() { if let text = textEditor { text.selectAll(nil) } else { engine.selectAll() } }
    func undo() { if let text = textEditor { text.undoManager?.undo() } else { engine.undo() } }
    func redo() { if let text = textEditor { text.undoManager?.redo() } else { engine.redo() } }

    func confirmDiscard() -> Bool {
        engine.finishEditing()
        guard engine.isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = L10n.tr("Save changes to %@?", fileURL?.lastPathComponent ?? L10n.tr("Untitled"))
        alert.informativeText = L10n.tr("Your changes will be lost if you don’t save them.")
        alert.addButton(withTitle: L10n.tr("Save"))
        alert.addButton(withTitle: L10n.tr("Cancel"))
        alert.addButton(withTitle: L10n.tr("Don’t Save"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }
    func newDocument() {
        (workspace ?? .shared).newDocument()
    }
    func openDocument() {
        showWindow()
        let panel = NSOpenPanel()
        panel.title = L10n.tr("Open Image")
        panel.prompt = L10n.tr("Open")
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { panel.urls.forEach { openURL($0) } }
    }
    func openURL(_ url: URL) {
        (workspace ?? .shared).openURL(url)
    }
    func newFromClipboard() {
        guard let image = ImageImport.image(from: .general, optimizeScreenshots: AppPreferences.shared.optimizeScreenshots) else {
            showError(L10n.tr("Copy an image first, then choose New from Clipboard.")); return
        }
        do {
            try (workspace ?? .shared).openImage(image, unsaved: true)
        } catch { showError(error.localizedDescription) }
    }

    @discardableResult
    func save(asNew: Bool = false) -> Bool {
        engine.finishEditing()
        engine.commitSelection()
        var target = asNew ? nil : fileURL
        if let url = target, !["png", "jpg", "jpeg"].contains(url.pathExtension.lowercased()) { target = nil }
        if target == nil {
            let panel = NSSavePanel()
            panel.title = L10n.tr("Save Image")
            panel.prompt = L10n.tr("Save")
            panel.allowedContentTypes = [.png, .jpeg]
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = fileURL.map { $0.deletingPathExtension().lastPathComponent + ".png" } ?? L10n.tr("Untitled") + ".png"
            guard panel.runModal() == .OK, let url = panel.url else { return false }
            target = url
        }
        guard let url = target else { return false }
        do {
            let isJPEG = ["jpg", "jpeg"].contains(url.pathExtension.lowercased())
            let data = try isJPEG ? engine.exportJPEG() : engine.exportPNG()
            try data.write(to: url, options: .atomic)
            fileURL = url; engine.markSaved(); syncTitle()
            return true
        } catch { showError(error.localizedDescription); return false }
    }
    func presentResize(scale: Bool) {
        engine.finishEditing(); scaleOnResize = scale; resizePresented = true
    }
    func zoomIn() { engine.zoom = min(8, engine.zoom * 1.25) }
    func zoomOut() { engine.zoom = max(0.05, engine.zoom / 1.25) }
    func showError(_ message: String) {
        let alert = NSAlert(); alert.messageText = message; alert.addButton(withTitle: L10n.tr("OK")); alert.runModal()
    }
}

private struct EditorRootView: View {
    @ObservedObject var controller: AppController
    @ObservedObject private var preferences = AppPreferences.shared

    var body: some View {
        EditorView(controller: controller, engine: controller.engine)
            .frame(minWidth: 760, minHeight: 540)
            .preferredColorScheme(preferences.theme.colorScheme)
            .environment(\.locale, preferences.language.locale)
    }
}
