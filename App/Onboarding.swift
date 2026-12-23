import MaclovingOnboarding
import PeekPackKit
import SwiftUI

/// First-run onboarding: three pages through the shared Macloving template, in PeekPack's look.
@MainActor
enum Onboarding {
    static var style: OnboardingStyle {
        var style = OnboardingStyle()
        style.titleFont = .pp((.displayBlack, 28), relativeTo: .largeTitle)
        style.messageFont = .pp((.text, 15), relativeTo: .title3)
        style.itemTitleFont = .pp((.textMedium, 13), relativeTo: .headline)
        style.bodyFont = .pp((.text, 13))
        style.noteFont = .pp((.text, 12), relativeTo: .callout)
        style.keyFont = .pp((.monoMedium, 18), relativeTo: .title2)
        style.primaryText = .ppPrimary
        style.secondaryText = .ppSecondary
        style.accent = .ppRed
        style.groupBackground = .ppCard
        style.separator = .ppRule
        style.cornerRadius = PP.Radius.card
        style.background = AnyView(Color.ppStock)
        style.primaryButton = OnboardingButtonStyle { configuration in
            configuration.label
                .font(.pp(PP.TypeScale.bodyMedium))
                .foregroundStyle(Color.ppStock)
                .padding(.horizontal, PP.Space.l)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: PP.Radius.control).fill(Color.ppPrimary))
                .opacity(configuration.isPressed ? 0.75 : 1)
        }
        style.secondaryButton = OnboardingButtonStyle { configuration in
            configuration.label
                .font(.pp(PP.TypeScale.body))
                .foregroundStyle(Color.ppPrimary)
                .padding(.horizontal, PP.Space.m)
                .padding(.vertical, 6)
                .overlay(RoundedRectangle(cornerRadius: PP.Radius.control).strokeBorder(Color.ppControl, lineWidth: PP.Stroke.hairline))
                .opacity(configuration.isPressed ? 0.75 : 1)
        }
        return style
    }

    @OnboardingBuilder
    static func pages() -> [OnboardingPage] {
        OnboardingPage.welcome(
            title: MaclovingOnboarding.welcomeTitle,
            message: "Select a file in Finder and press space: code in colour, Markdown set as a page, data as a tree, tables and archives."
        ) {
            OnboardingSpecimen()
        }
        OnboardingPage.custom(
            id: "extensions",
            title: "It works inside Quick Look",
            message: "There is nothing to allow. PeekPack’s previews start once it is in Applications and has been opened. Each one can be turned off in System Settings."
        ) {
            OnboardingExtensions()
        }
        OnboardingPage.done(
            title: "Try it on any file",
            message: "Three places to start.",
            finishTitle: "Open PeekPack"
        ) {
            OnboardingStartKeys()
        }
    }
}

/// A live piece of the real preview: a few lines of Swift set in the chosen theme.
struct OnboardingSpecimen: View {
    var body: some View {
        if let url = AppModel.sample(for: .sourceCode) {
            PreviewHost(url: url, settings: SettingsStore().load(), showsHeader: false, ignoreDisabled: true)
                .allowsHitTesting(false)
                .frame(width: 504, height: 132)
                .clipShape(RoundedRectangle(cornerRadius: PP.Radius.card))
                .overlay(RoundedRectangle(cornerRadius: PP.Radius.card).strokeBorder(Color.ppRule, lineWidth: PP.Stroke.hairline))
                .accessibilityLabel("A Swift file as PeekPack previews it")
        }
    }
}

/// The six previews and where macOS lists them, with the button that opens that pane.
struct OnboardingExtensions: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PP.Space.s) {
            ForEach(PreviewFamily.allCases) { family in
                HStack(alignment: .firstTextBaseline, spacing: PP.Space.m) {
                    Text(family.extensionName)
                        .font(.pp(PP.TypeScale.bodyMedium))
                        .foregroundStyle(Color.ppPrimary)
                        .frame(width: 150, alignment: .leading)
                    Text(family.types.map(\.title).joined(separator: ", "))
                        .font(.pp(PP.TypeScale.caption))
                        .foregroundStyle(Color.ppSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            Button("Open Extension Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.quicklook.preview") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(InkButtonStyle())
            .padding(.top, PP.Space.s)
        }
        .padding(PP.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppCard)
        .overlay(RoundedRectangle(cornerRadius: PP.Radius.card).strokeBorder(Color.ppRule, lineWidth: PP.Stroke.hairline))
    }
}

/// The last page: the key in Finder and the two sections of this window to try first.
struct OnboardingStartKeys: View {
    private let rows: [(key: String, title: String, detail: String)] = [
        ("space", "In Finder", "Select a file and press space. Press it again to close."),
        ("⌘3", "Proof", "Drop any file on this window to see it the way Quick Look will."),
        ("⌘2", "Setting", "Pick a theme, a code font and a size. The next preview uses them."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: PP.Space.m) {
            ForEach(rows, id: \.key) { row in
                HStack(alignment: .firstTextBaseline, spacing: PP.Space.m) {
                    Text(row.key)
                        .font(.pp((.monoMedium, 13)))
                        .foregroundStyle(Color.ppPrimary)
                        .padding(.horizontal, PP.Space.s)
                        .padding(.vertical, 3)
                        .frame(minWidth: 64)
                        .background(RoundedRectangle(cornerRadius: PP.Radius.control).fill(Color.ppCard))
                        .overlay(RoundedRectangle(cornerRadius: PP.Radius.control).strokeBorder(Color.ppControl, lineWidth: PP.Stroke.hairline))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title)
                            .font(.pp(PP.TypeScale.bodyMedium))
                            .foregroundStyle(Color.ppPrimary)
                        Text(row.detail)
                            .font(.pp(PP.TypeScale.body))
                            .foregroundStyle(Color.ppSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
