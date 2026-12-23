import MaclovingKit
import MaclovingOnboarding
import PeekPackKit
import SwiftUI

@main
struct PeekPackApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var macloving = Macloving(appSlug: "peekpack")
    @State private var model = AppModel()

    init() {
        Fonts.registerIfNeeded()
        #if DEBUG
        // Debug builds never show Sparkle's "check automatically?" question; it would stop scripted runs.
        UserDefaults.standard.register(defaults: ["SUEnableAutomaticChecks": false])
        if UserDefaults.standard.object(forKey: "SUEnableAutomaticChecks") == nil {
            UserDefaults.standard.set(false, forKey: "SUEnableAutomaticChecks")
        }
        #endif
    }

    var body: some Scene {
        Window("PeekPack", id: "main") {
            MainView()
                .environment(model)
                .environmentObject(macloving)
                .maclovingOnboarding(style: Onboarding.style, pages: Onboarding.pages)
                .task { delegate.model = model; await DebugTools.runIfRequested(model: model) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 780)
        .commands {
            MaclovingCommands(macloving: macloving)
            MaclovingOnboardingCommand(style: Onboarding.style, pages: Onboarding.pages)
            PeekPackCommands(model: model)
        }

        Settings {
            SettingView()
                .environment(model)
                .frame(width: 860, height: 680)
                .background(Color.ppStock)
        }
    }
}

/// Files opened with PeekPack (from Finder's Open With or a drop on the Dock icon) are proofed.
final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor var model: AppModel?
    @MainActor private var pending: URL?

    @MainActor func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        if let model { model.proof(url) } else { pending = url }
    }

    @MainActor func applicationWillFinishLaunching(_ notification: Notification) {
        Benchmark.runIfRequested()
    }

    @MainActor func applicationDidFinishLaunching(_ notification: Notification) {
        if let pending, let model { model.proof(pending) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct PeekPackCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open…") { model.openFile() }
                .keyboardShortcut("o", modifiers: .command)
        }
        CommandGroup(replacing: .undoRedo) {
            Button(model.undo.canUndo ? "Undo \(model.undo.undoActionName)" : "Undo") { model.undo.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!model.undo.canUndo)
            Button(model.undo.canRedo ? "Redo \(model.undo.redoActionName)" : "Redo") { model.undo.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!model.undo.canRedo)
        }
        CommandGroup(before: .sidebar) {
            ForEach(Section.allCases) { section in
                Button(section.title) { model.section = section }
                    .keyboardShortcut(section.shortcut, modifiers: .command)
            }
            Divider()
        }
        CommandMenu("Preview") {
            Menu("Theme") {
                ForEach(ThemeID.allCases) { theme in
                    Button(theme.title) { model.update(\.theme, to: theme, name: "Change Theme") }
                }
            }
            Button("Bigger Text") { model.update(\.fontSize, to: min(PeekSettings.fontSizes.upperBound, model.settings.fontSize + 1), name: "Change Size") }
                .keyboardShortcut("+", modifiers: .command)
            Button("Smaller Text") { model.update(\.fontSize, to: max(PeekSettings.fontSizes.lowerBound, model.settings.fontSize - 1), name: "Change Size") }
                .keyboardShortcut("-", modifiers: .command)
            Divider()
            Toggle("Line Numbers", isOn: model.binding(\.showLineNumbers, name: "Line Numbers"))
                .keyboardShortcut("l", modifiers: [.command, .option])
            Toggle("Wrap Long Lines", isOn: model.binding(\.wrapLines, name: "Wrap Lines"))
                .keyboardShortcut("w", modifiers: [.command, .option])
            Divider()
            Button("Reset to Defaults") { model.resetSettings() }
        }
    }
}
