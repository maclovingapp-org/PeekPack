import MaclovingKit
import PeekPackKit
import SwiftUI

/// The main window: a masthead with the four sections, set like the cover of a specimen book.
struct MainView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            Masthead()
            Rule(colour: .ppPrimary)
            if model.settingsAreNewer || model.settingsWereDamaged {
                SettingsWarning(newer: model.settingsAreNewer)
            }
            ZStack {
                switch model.section {
                case .specimens: SpecimensView()
                case .setting: SettingView()
                case .proof: ProofView()
                case .extensions: ExtensionsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.ppStock)
        .frame(minWidth: PP.Layout.minWindowWidth, minHeight: PP.Layout.minWindowHeight)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            ProofView.load(providers) { url in model.proof(url) }
            return true
        }
        .onOpenURL { url in if url.isFileURL { model.proof(url) } }
    }
}

struct Masthead: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: PP.Space.m) {
            Text("PeekPack")
                .font(.pp(PP.TypeScale.masthead, relativeTo: .largeTitle))
                .foregroundStyle(Color.ppPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Specimens of every file it previews")
                .font(.pp(PP.TypeScale.caption))
                .foregroundStyle(Color.ppSecondary)
                .lineLimit(1)
                .layoutPriority(-1)
            Spacer(minLength: PP.Space.l)
            HStack(spacing: PP.Space.xs) {
                ForEach(Section.allCases) { section in
                    InkTab(title: section.title, isSelected: model.section == section) {
                        model.section = section
                    }
                    .help(section.title + " (⌘" + String(section.shortcut.character) + ")")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Sections")
        }
        .padding(.leading, 84) // room for the window buttons
        .padding(.trailing, PP.Space.xl)
        .padding(.top, PP.Space.s)
        .padding(.bottom, PP.Space.s)
        .frame(height: 52)
    }
}

struct SettingsWarning: View {
    let newer: Bool
    var body: some View {
        HStack(spacing: PP.Space.s) {
            GlyphView(.warning, size: 14, colour: .ppRed)
            Text(newer
                 ? "These settings were saved by a newer PeekPack. They are shown here but not changed."
                 : "PeekPack’s settings couldn’t be read, so they were set aside and the defaults are in use.")
                .font(.pp(PP.TypeScale.caption))
                .foregroundStyle(Color.ppPrimary)
            Spacer()
        }
        .padding(.horizontal, PP.Space.xl)
        .padding(.vertical, PP.Space.s)
        .background(Color.ppWell)
    }
}

/// Shows a preview (the same controller the Quick Look extensions use) inside SwiftUI.
struct PreviewHost: NSViewControllerRepresentable {
    let url: URL
    let settings: PeekSettings
    var showsHeader = true
    var ignoreDisabled = false
    var onLoad: ((PreviewModel) -> Void)? = nil

    func makeNSViewController(context: Context) -> PreviewViewController {
        let controller = PreviewViewController()
        controller.showsHeader = showsHeader
        context.coordinator.load(controller, url: url, settings: settings, ignoreDisabled: ignoreDisabled, onLoad: onLoad)
        return controller
    }

    func updateNSViewController(_ controller: PreviewViewController, context: Context) {
        controller.showsHeader = showsHeader
        if context.coordinator.url != url || context.coordinator.settings != settings {
            context.coordinator.load(controller, url: url, settings: settings, ignoreDisabled: ignoreDisabled, onLoad: onLoad)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        var url: URL?
        var settings: PeekSettings?
        var task: Task<Void, Never>?

        func load(_ controller: PreviewViewController, url: URL, settings: PeekSettings, ignoreDisabled: Bool, onLoad: ((PreviewModel) -> Void)?) {
            self.url = url
            self.settings = settings
            task?.cancel()
            task = Task {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                let model = await controller.load(url, settings: settings, ignoreDisabled: ignoreDisabled)
                onLoad?(model)
            }
        }
    }
}
