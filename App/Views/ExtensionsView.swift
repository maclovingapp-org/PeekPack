import PeekPackKit
import SwiftUI

/// Which extension handles which type, and where to turn extensions on or off in macOS.
struct ExtensionsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PP.Space.xl) {
                VStack(alignment: .leading, spacing: PP.Space.s) {
                    Text("Extensions").font(.pp(PP.TypeScale.title, relativeTo: .title2)).foregroundStyle(Color.ppPrimary).accessibilityAddTraits(.isHeader)
                    Text("PeekPack adds six Quick Look previews and one thumbnail maker to macOS. They are on once PeekPack is in your Applications folder and has been opened once. macOS lists them under Quick Look in System Settings, where each can be turned off.")
                        .font(.pp(PP.TypeScale.body))
                        .foregroundStyle(Color.ppSecondary)
                        .frame(maxWidth: 640, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: PP.Space.s) {
                        Button("Open Extension Settings") { openExtensionSettings() }
                            .buttonStyle(InkButtonStyle(prominent: true))
                        Text("General › Login Items & Extensions › Quick Look")
                            .font(.pp(PP.TypeScale.caption))
                            .foregroundStyle(Color.ppSecondary)
                    }
                    .padding(.top, PP.Space.xs)
                }

                VStack(spacing: 0) {
                    headerRow
                    Rule(colour: .ppPrimary)
                    ForEach(PreviewFamily.allCases) { family in
                        familyRow(family)
                        Rule()
                    }
                    thumbnailRow
                }
                .background(Color.ppCard)
                .overlay(RoundedRectangle(cornerRadius: PP.Radius.card).strokeBorder(Color.ppRule, lineWidth: PP.Stroke.hairline))
                .clipShape(RoundedRectangle(cornerRadius: PP.Radius.card))

                VStack(alignment: .leading, spacing: PP.Space.s) {
                    Text("What macOS keeps for itself").font(.pp(PP.TypeScale.cardTitle, relativeTo: .headline)).foregroundStyle(Color.ppPrimary)
                    ForEach(Array(Self.systemKept.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .firstTextBaseline, spacing: PP.Space.s) {
                            Text(item.0).font(.pp(PP.TypeScale.code)).foregroundStyle(Color.ppPrimary).frame(width: 120, alignment: .leading)
                            Text(item.1).font(.pp(PP.TypeScale.caption)).foregroundStyle(Color.ppSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text("If a preview looks stale after an update, quit and reopen Finder, or log out and back in.")
                        .font(.pp(PP.TypeScale.caption))
                        .foregroundStyle(Color.ppSecondary)
                        .padding(.top, PP.Space.xs)
                }
                .frame(maxWidth: 640, alignment: .leading)
            }
            .padding(PP.Space.xl)
        }
    }

    static let systemKept: [(String, String)] = [
        (".ts", "macOS reads .ts as an MPEG video. TypeScript in .tsx, .mts and .cts files is previewed."),
        (".html, .svg", "macOS renders web pages and SVG images itself; PeekPack leaves them."),
        (".txt", "Plain text stays with macOS, which already shows it well."),
        ("No extension", "Files such as Makefile or Dockerfile have no type to claim; PeekPack previews them only if another app gives them one."),
    ]

    private var headerRow: some View {
        HStack(spacing: PP.Space.m) {
            Text("Extension").frame(width: 170, alignment: .leading)
            Text("Types").frame(maxWidth: .infinity, alignment: .leading)
            Text("In PeekPack").frame(width: 96, alignment: .leading)
        }
        .font(.pp(PP.TypeScale.label))
        .kerning(0.8)
        .foregroundStyle(Color.ppSecondary)
        .padding(.horizontal, PP.Space.l)
        .padding(.vertical, PP.Space.s)
        .accessibilityHidden(true)
    }

    private func familyRow(_ family: PreviewFamily) -> some View {
        let types = family.types
        let onCount = types.filter { model.isEnabled($0) }.count
        return HStack(alignment: .firstTextBaseline, spacing: PP.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(family.extensionName).font(.pp(PP.TypeScale.bodyMedium)).foregroundStyle(Color.ppPrimary)
                Text(family.bundleIdentifier.replacingOccurrences(of: "com.macloving.peekpack.", with: ""))
                    .font(.pp(PP.TypeScale.label)).foregroundStyle(Color.ppSecondary)
            }
            .frame(width: 170, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(types.map(\.title).joined(separator: ", ")).font(.pp(PP.TypeScale.body)).foregroundStyle(Color.ppPrimary)
                Text("\(family.contentTypes.count) content types" + (family.importedExtensions.isEmpty ? "" : ", including " + family.importedExtensions.prefix(8).map { "." + $0 }.joined(separator: " ") + (family.importedExtensions.count > 8 ? " and more" : "")))
                    .font(.pp(PP.TypeScale.caption)).foregroundStyle(Color.ppSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(onCount == types.count ? "All on" : onCount == 0 ? "All off" : "\(onCount) of \(types.count) on")
                .font(.pp(PP.TypeScale.caption))
                .foregroundStyle(onCount == types.count ? Color.ppPrimary : Color.ppRed)
                .frame(width: 96, alignment: .leading)
        }
        .padding(.horizontal, PP.Space.l)
        .padding(.vertical, PP.Space.m)
        .accessibilityElement(children: .combine)
    }

    private var thumbnailRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: PP.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PeekPack Thumbnails").font(.pp(PP.TypeScale.bodyMedium)).foregroundStyle(Color.ppPrimary)
                Text("Thumbnails").font(.pp(PP.TypeScale.label)).foregroundStyle(Color.ppSecondary)
            }
            .frame(width: 170, alignment: .leading)
            Text("Finder icons and Gallery view for every type except archives, which keep their icon.")
                .font(.pp(PP.TypeScale.body)).foregroundStyle(Color.ppPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Follows types").font(.pp(PP.TypeScale.caption)).foregroundStyle(Color.ppSecondary).frame(width: 96, alignment: .leading)
        }
        .padding(.horizontal, PP.Space.l)
        .padding(.vertical, PP.Space.m)
        .accessibilityElement(children: .combine)
    }

    private func openExtensionSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.quicklook.preview",
            "x-apple.systempreferences:com.apple.LoginItems-Settings.extension",
            "x-apple.systempreferences:com.apple.ExtensionsPreferences",
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) { return }
        }
    }
}
