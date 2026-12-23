import PeekPackKit
import SwiftUI
import UniformTypeIdentifiers

/// The proof area: drop any file (or open one) and see it exactly as Quick Look will show it.
struct ProofView: View {
    @Environment(AppModel.self) private var model
    @State private var targeted = false
    @State private var loaded: PreviewModel?

    var body: some View {
        VStack(alignment: .leading, spacing: PP.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: PP.Space.m) {
                VStack(alignment: .leading, spacing: PP.Space.xxs) {
                    Text("Proof").font(.pp(PP.TypeScale.title, relativeTo: .title2)).foregroundStyle(Color.ppPrimary).accessibilityAddTraits(.isHeader)
                    Text(status).font(.pp(PP.TypeScale.caption)).foregroundStyle(Color.ppSecondary)
                }
                Spacer()
                if model.proofURL != nil {
                    Button("Clear") { model.proofURL = nil; loaded = nil }
                        .buttonStyle(InkButtonStyle())
                        .keyboardShortcut(.delete, modifiers: .command)
                }
                Button("Open…") { model.openFile() }
                    .buttonStyle(InkButtonStyle(prominent: true))
                    .keyboardShortcut("o", modifiers: .command)
            }
            ZStack {
                if let url = model.proofURL {
                    PreviewHost(url: url, settings: model.settings, ignoreDisabled: true) { loaded = $0 }
                        .id(url)
                        .clipShape(RoundedRectangle(cornerRadius: PP.Radius.card))
                        .overlay(RoundedRectangle(cornerRadius: PP.Radius.card).strokeBorder(Color.ppRule, lineWidth: PP.Stroke.hairline))
                } else {
                    emptyState
                }
                if targeted {
                    RoundedRectangle(cornerRadius: PP.Radius.card)
                        .strokeBorder(Color.ppRed, style: StrokeStyle(lineWidth: PP.Stroke.focus, dash: [6, 4]))
                        .background(Color.ppRed.opacity(0.05))
                        .allowsHitTesting(false)
                }
            }
            .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                Self.load(providers) { url in model.proof(url) }
                return true
            }
        }
        .padding(PP.Space.xl)
        .onChange(of: model.proofURL) { loaded = nil }
    }

    private var status: String {
        guard let url = model.proofURL else { return "Drop a file here, or choose Open. Nothing is changed or uploaded." }
        guard let loaded else { return "Reading \(url.lastPathComponent)…" }
        if let type = loaded.type {
            if !model.isEnabled(type) {
                return "\(type.title) is turned off, so Quick Look shows macOS’s own preview. This is how PeekPack would show it."
            }
            return "Quick Look shows this with \(type.family.extensionName)."
        }
        return "PeekPack doesn’t claim this kind of file, so Quick Look uses macOS’s own preview. This is how it reads as text."
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: PP.Space.m) {
            GlyphView(.drop, size: 32, colour: .ppSecondary)
            Text("Drop a file to proof it")
                .font(.pp(PP.TypeScale.cardTitle, relativeTo: .headline))
                .foregroundStyle(Color.ppPrimary)
            Text("Code, Markdown, JSON, YAML, TOML, XML, property lists, CSV and TSV tables, archives, subtitles, logs and notebooks. It shows the same preview Finder will, with your settings.")
                .font(.pp(PP.TypeScale.body))
                .foregroundStyle(Color.ppSecondary)
                .frame(maxWidth: 460, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PP.Space.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.ppWell)
        .overlay(RoundedRectangle(cornerRadius: PP.Radius.card).strokeBorder(Color.ppControl, style: StrokeStyle(lineWidth: PP.Stroke.hairline, dash: [4, 3])))
        .clipShape(RoundedRectangle(cornerRadius: PP.Radius.card))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Drop area. Drop a file here to proof it, or choose Open.")
    }

    static func load(_ providers: [NSItemProvider], then: @escaping @MainActor (URL) -> Void) {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else { return }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in then(url) }
        }
    }
}
