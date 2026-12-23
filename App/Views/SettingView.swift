import PeekPackKit
import SwiftUI

/// Theme, font and size, and how files open. Changes apply to the next preview Quick Look shows.
struct SettingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: PP.Space.xxl) {
                VStack(alignment: .leading, spacing: PP.Space.xl) {
                    group("Theme", note: "Every theme has a light and a dark version that follow your Mac.") {
                        VStack(alignment: .leading, spacing: PP.Space.s) {
                            ForEach(ThemeID.allCases) { theme in ThemeRow(theme: theme) }
                        }
                    }
                    group("Type", note: "Used for code, data and logs. Markdown and notebooks set their text in Red Hat Text at this size plus two.") {
                        VStack(alignment: .leading, spacing: PP.Space.m) {
                            row("Font") {
                                InkChoice(label: "Code font", options: CodeFont.allCases.map { ($0, $0.title) }, selection: model.binding(\.codeFont, name: "Change Font"))
                            }
                            row("Size") {
                                SizeStepper(value: model.binding(\.fontSize, name: "Change Size"), range: PeekSettings.fontSizes)
                            }
                        }
                    }
                    group("Layout", note: nil) {
                        VStack(alignment: .leading, spacing: PP.Space.m) {
                            SettingSwitch(title: "Line numbers", detail: "Numbers beside code, data and logs.", isOn: model.binding(\.showLineNumbers, name: "Line Numbers"))
                            Rule()
                            SettingSwitch(title: "Wrap long lines", detail: "Off scrolls sideways instead, so code keeps its shape.", isOn: model.binding(\.wrapLines, name: "Wrap Lines"))
                        }
                    }
                    group("Opening", note: "Each preview has a switch at the top right to change view. These choose where it starts.") {
                        VStack(alignment: .leading, spacing: PP.Space.m) {
                            row("Markdown") {
                                InkChoice(label: "Markdown opens as", options: [(false, "Rendered"), (true, "Source")], selection: model.binding(\.markdownOpensAsSource, name: "Markdown View"))
                            }
                            row("Data files") {
                                InkChoice(label: "Data files open as", options: [(false, "Tree"), (true, "Text")], selection: model.binding(\.dataOpensAsText, name: "Data View"))
                            }
                        }
                    }
                    HStack {
                        Button("Reset to Defaults") { model.resetSettings() }
                            .buttonStyle(InkButtonStyle())
                            .disabled(model.settings == PeekSettings())
                            .help(model.settings == PeekSettings() ? "The settings are already the defaults." : "Theme, type and layout go back to how PeekPack started. Turned-off types are turned back on.")
                    }
                }
                .frame(minWidth: 320, maxWidth: 440, alignment: .leading)

                VStack(alignment: .leading, spacing: PP.Space.s) {
                    CatalogueLabel(text: "Proof of this setting")
                    if let url = AppModel.sample(for: .sourceCode) {
                        PreviewHost(url: url, settings: model.settings, ignoreDisabled: true)
                            .frame(minHeight: 380)
                            .clipShape(RoundedRectangle(cornerRadius: PP.Radius.card))
                            .overlay(RoundedRectangle(cornerRadius: PP.Radius.card).strokeBorder(Color.ppRule, lineWidth: PP.Stroke.hairline))
                    }
                    Text("The next file you preview in Finder uses these settings.")
                        .font(.pp(PP.TypeScale.caption))
                        .foregroundStyle(Color.ppSecondary)
                }
                .frame(minWidth: 300, maxWidth: .infinity, alignment: .topLeading)
            }
            .padding(PP.Space.xl)
        }
    }

    private func group<Content: View>(_ title: String, note: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: PP.Space.m) {
            VStack(alignment: .leading, spacing: PP.Space.xxs) {
                Text(title)
                    .font(.pp(PP.TypeScale.cardTitle, relativeTo: .headline))
                    .foregroundStyle(Color.ppPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let note {
                    Text(note)
                        .font(.pp(PP.TypeScale.caption))
                        .foregroundStyle(Color.ppSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content()
        }
    }

    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: PP.Space.m) {
            Text(label)
                .font(.pp(PP.TypeScale.body))
                .foregroundStyle(Color.ppPrimary)
                .frame(width: 84, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }
}

/// A theme as a selectable row: its swatches (paper, ink, three token colours) and its name.
struct ThemeRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    let theme: ThemeID
    @FocusState private var focused: Bool

    var body: some View {
        let chosen = model.settings.theme == theme
        let palette = SyntaxTheme.named(theme)
        Button {
            model.update(\.theme, to: theme, name: "Change Theme")
        } label: {
            HStack(spacing: PP.Space.m) {
                swatches(palette)
                VStack(alignment: .leading, spacing: 1) {
                    Text(theme.title).font(.pp(chosen ? PP.TypeScale.bodyMedium : PP.TypeScale.body)).foregroundStyle(Color.ppPrimary)
                    Text(theme.blurb).font(.pp(PP.TypeScale.caption)).foregroundStyle(Color.ppSecondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                if chosen { GlyphView(.check, size: 14, colour: .ppRed) }
            }
            .padding(PP.Space.s)
            .background(chosen ? Color.ppCard : Color.clear)
            .overlay(RoundedRectangle(cornerRadius: PP.Radius.control).strokeBorder(chosen ? Color.ppPrimary : Color.ppRule, lineWidth: chosen ? PP.Stroke.ink : PP.Stroke.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .focused($focused)
        .overlay(FocusRing(isFocused: focused))
        .accessibilityLabel("\(theme.title) theme")
        .accessibilityHint(theme.blurb)
        .accessibilityAddTraits(chosen ? [.isSelected, .isButton] : .isButton)
    }

    private func swatches(_ palette: SyntaxTheme) -> some View {
        let dark = scheme == .dark
        let pick: (UInt32, UInt32) -> Color = { light, darkValue in Color(nsColor: NSColor(srgbRed: CGFloat(((dark ? darkValue : light) >> 16) & 0xFF) / 255, green: CGFloat(((dark ? darkValue : light) >> 8) & 0xFF) / 255, blue: CGFloat((dark ? darkValue : light) & 0xFF) / 255, alpha: 1)) }
        let paper = palette.paperHexes
        let kinds: [TokenKind] = [.plain, .keyword, .type, .string, .number]
        return HStack(spacing: 0) {
            ForEach(kinds, id: \.rawValue) { kind in
                let hex = palette.hexes(for: kind)
                Text("a")
                    .font(.pp((.monoBold, 13)))
                    .foregroundStyle(pick(hex.light, hex.dark))
                    .frame(width: 16, height: 30)
            }
        }
        .padding(.horizontal, PP.Space.xs)
        .background(pick(paper.light, paper.dark))
        .overlay(Rectangle().strokeBorder(Color.ppRule, lineWidth: PP.Stroke.hairline))
        .accessibilityHidden(true)
    }
}
