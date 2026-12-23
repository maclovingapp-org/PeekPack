import AppKit
import MaclovingKit
import Observation
import PeekPackKit
import SwiftUI

enum Section: String, CaseIterable, Identifiable {
    case specimens, setting, proof, extensions
    var id: String { rawValue }

    var title: String {
        switch self {
        case .specimens: "Specimens"
        case .setting: "Setting"
        case .proof: "Proof"
        case .extensions: "Extensions"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .specimens: "1"
        case .setting: "2"
        case .proof: "3"
        case .extensions: "4"
        }
    }
}

/// The app's state: the shared settings, the open section and the file being proofed.
@MainActor
@Observable
final class AppModel {
    private let store = SettingsStore()
    private(set) var settingsAreNewer = false
    private(set) var settingsWereDamaged = false

    var settings: PeekSettings {
        didSet {
            guard settings != oldValue else { return }
            if !store.save(settings) { settingsAreNewer = true }
            settingsRevision += 1
        }
    }

    /// Changes whenever the settings do, so previews can redraw.
    private(set) var settingsRevision = 0
    var section: Section = .specimens
    var proofURL: URL?
    /// Undo for settings changes.
    let undo = UndoManager()

    init() {
        switch store.loadResult() {
        case let .loaded(s): settings = s
        case let .newer(s): settings = s; settingsAreNewer = true
        case .damaged: settings = PeekSettings(); settingsWereDamaged = true
        case .defaults: settings = PeekSettings()
        }
    }

    func binding<T>(_ keyPath: WritableKeyPath<PeekSettings, T>, name: String) -> Binding<T> {
        Binding(
            get: { self.settings[keyPath: keyPath] },
            set: { newValue in self.update(keyPath, to: newValue, name: name) }
        )
    }

    /// Changes one setting, undoably.
    func update<T>(_ keyPath: WritableKeyPath<PeekSettings, T>, to value: T, name: String) {
        let old = settings
        settings[keyPath: keyPath] = value
        guard settings != old else { return }
        undo.registerUndo(withTarget: self) { model in
            let redo = model.settings
            model.settings = old
            model.undo.registerUndo(withTarget: model) { $0.settings = redo }
        }
        undo.setActionName(name)
    }

    func isEnabled(_ type: SpecimenType) -> Bool { settings.isEnabled(type) }

    func setEnabled(_ type: SpecimenType, _ on: Bool) {
        var disabled = settings.disabledTypes
        if on { disabled.remove(type) } else { disabled.insert(type) }
        update(\.disabledTypes, to: disabled, name: on ? "Turn On \(type.title)" : "Turn Off \(type.title)")
    }

    func enabledBinding(_ type: SpecimenType) -> Binding<Bool> {
        Binding(get: { self.isEnabled(type) }, set: { self.setEnabled(type, $0) })
    }

    func resetSettings() {
        update(\.self, to: PeekSettings(), name: "Reset Settings")
    }

    // MARK: Proof

    func proof(_ url: URL) {
        proofURL = url
        section = .proof
    }

    func openFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a file to see it as Quick Look will."
        panel.prompt = "Proof"
        if panel.runModal() == .OK, let url = panel.url { proof(url) }
    }

    /// The bundled sample for a type, used on its specimen card.
    static func sample(for type: SpecimenType) -> URL? {
        let name: String = switch type {
        case .sourceCode: "sample.swift"
        case .markdown: "README.md"
        case .json: "sample.json"
        case .yaml: "sample.yaml"
        case .toml: "sample.toml"
        case .xml: "sample.xml"
        case .propertyList: "sample.plist"
        case .csv: "sample.csv"
        case .tsv: "sample.tsv"
        case .archive: "sample.zip"
        case .subtitles: "sample.srt"
        case .log: "press.log"
        case .notebook: "ink.ipynb"
        }
        return Bundle.main.url(forResource: name, withExtension: nil, subdirectory: "Samples")
            ?? Bundle.main.url(forResource: (name as NSString).deletingPathExtension, withExtension: (name as NSString).pathExtension)
    }
}
