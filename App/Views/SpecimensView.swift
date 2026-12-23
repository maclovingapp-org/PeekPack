import PeekPackKit
import SwiftUI

/// One card per file type, on a strict grid: catalogue number, name, extensions, the real sample
/// rendered exactly as Quick Look shows it, and the switch that turns the type on or off.
struct SpecimensView: View {
    @Environment(AppModel.self) private var model

    private let columns = [GridItem(.adaptive(minimum: PP.Layout.cardMinWidth, maximum: 420), spacing: PP.Space.l, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PP.Space.xl) {
                header
                LazyVGrid(columns: columns, alignment: .leading, spacing: PP.Space.l) {
                    ForEach(SpecimenType.allCases) { type in
                        SpecimenCard(type: type, number: number(of: type))
                    }
                }
            }
            .padding(.horizontal, PP.Space.xl)
            .padding(.vertical, PP.Space.xl)
        }
        .scrollContentBackground(.hidden)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: PP.Space.xs) {
            Text("Press space in Finder and see the file.")
                .font(.pp(PP.TypeScale.cardTitle, relativeTo: .title3))
                .foregroundStyle(Color.ppPrimary)
            Text("Each card is a real file set the way Quick Look shows it with your settings. Turn a type off and macOS shows its own preview again.")
                .font(.pp(PP.TypeScale.body))
                .foregroundStyle(Color.ppSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 620, alignment: .leading)
        }
    }

    private func number(of type: SpecimenType) -> Int { (SpecimenType.allCases.firstIndex(of: type) ?? 0) + 1 }
}

struct SpecimenCard: View {
    @Environment(AppModel.self) private var model
    let type: SpecimenType
    let number: Int

    var body: some View {
        let on = model.isEnabled(type)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                CatalogueLabel(text: String(format: "No. %02d", number), colour: on ? .ppRed : .ppSecondary)
                Spacer()
                StampToggle(label: "\(type.title) previews", isOn: model.enabledBinding(type))
            }
            .padding(.bottom, PP.Space.s)
            Text(type.title)
                .font(.pp(PP.TypeScale.cardTitle, relativeTo: .headline))
                .foregroundStyle(on ? Color.ppPrimary : Color.ppSecondary)
            Text(type.sampleExtensions.map { "." + $0 }.joined(separator: "  "))
                .font(.pp(PP.TypeScale.label))
                .foregroundStyle(Color.ppSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.top, PP.Space.xxs)
                .padding(.bottom, PP.Space.m)
            sample(on: on)
                .frame(height: PP.Layout.cardSampleHeight)
                .clipShape(RoundedRectangle(cornerRadius: PP.Radius.control))
                .overlay(RoundedRectangle(cornerRadius: PP.Radius.control).strokeBorder(Color.ppRule, lineWidth: PP.Stroke.hairline))
            Text(on ? footnote : "Off: Quick Look uses macOS’s own preview")
                .font(.pp(PP.TypeScale.caption))
                .foregroundStyle(on ? Color.ppSecondary : Color.ppRed)
                .padding(.top, PP.Space.s)
                .lineLimit(1)
        }
        .padding(PP.Space.l)
        .background(Color.ppCard)
        .overlay(RoundedRectangle(cornerRadius: PP.Radius.card).strokeBorder(Color.ppRule, lineWidth: PP.Stroke.hairline))
        .clipShape(RoundedRectangle(cornerRadius: PP.Radius.card))
        .contextMenu {
            if let url = AppModel.sample(for: type) {
                Button("Proof This Sample") { model.proof(url) }
            }
            Button(on ? "Turn Off \(type.title)" : "Turn On \(type.title)") { model.setEnabled(type, !on) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(type.title), \(on ? "on" : "off")")
    }

    private var footnote: String {
        // Checked in Quick Look (docs/CapabilityMatrix.md): macOS's own CSV previewer wins.
        if type == .csv { return "Quick Look keeps macOS’s CSV preview" }
        return type.family.extensionName + (type.hasThumbnail ? " · preview and thumbnail" : " · preview")
    }

    /// Samples are set a little smaller than the previews, so a card shows enough of the file.
    private var cardSettings: PeekSettings {
        var settings = model.settings
        settings.fontSize = min(settings.fontSize, 10)
        settings.showLineNumbers = false
        return settings
    }

    @ViewBuilder private func sample(on: Bool) -> some View {
        if let url = AppModel.sample(for: type) {
            PreviewHost(url: url, settings: cardSettings, showsHeader: false, ignoreDisabled: true)
                .allowsHitTesting(false)
                .opacity(on ? 1 : 0.4)
                .saturation(on ? 1 : 0)
                .accessibilityLabel("Sample \(type.title) file")
        } else {
            Color.ppWell
        }
    }
}
