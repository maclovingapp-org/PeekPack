import PeekPackKit
import SwiftUI

/// PeekPack's own controls: printed, flat, ink on stock. Every one is a real control with
/// keyboard focus, a visible focus ring and a VoiceOver label.

/// A text tab with a red underline when selected (the masthead and the Setting page use it).
struct InkTab: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            VStack(spacing: PP.Space.xs) {
                Text(title)
                    .font(.pp(isSelected ? PP.TypeScale.bodyMedium : PP.TypeScale.body))
                    .foregroundStyle(isSelected ? Color.ppPrimary : Color.ppSecondary)
                Rectangle()
                    .fill(isSelected ? Color.ppRed : Color.clear)
                    .frame(height: PP.Stroke.focus)
            }
            .fixedSize()
            .padding(.horizontal, PP.Space.s)
            .padding(.top, PP.Space.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .focused($focused)
        .overlay(FocusRing(isFocused: focused))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

/// The focus ring: a 2-point control-coloured outline, 3:1 against every surface.
struct FocusRing: View {
    let isFocused: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: PP.Radius.control)
            .strokeBorder(Color.ppRed, lineWidth: PP.Stroke.focus)
            .padding(-PP.Space.xxs)
            .opacity(isFocused ? 1 : 0)
            .allowsHitTesting(false)
    }
}

/// A switch drawn as a printed stamp: "On" in ink on a filled block, "Off" outlined.
struct StampToggle: View {
    let label: String
    @Binding var isOn: Bool
    @FocusState private var focused: Bool

    var body: some View {
        Button {
            withAnimation(PP.Motion.animation()) { isOn.toggle() }
        } label: {
            HStack(spacing: 0) {
                segment("On", active: isOn)
                segment("Off", active: !isOn)
            }
            .overlay(RoundedRectangle(cornerRadius: PP.Radius.control).strokeBorder(Color.ppControl, lineWidth: PP.Stroke.hairline))
            .clipShape(RoundedRectangle(cornerRadius: PP.Radius.control))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .focused($focused)
        .overlay(FocusRing(isFocused: focused))
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction { isOn.toggle() }
    }

    private func segment(_ text: String, active: Bool) -> some View {
        Text(text)
            .font(.pp(PP.TypeScale.label))
            .kerning(0.6)
            .foregroundStyle(active ? (text == "On" ? Color.ppStock : Color.ppPrimary) : Color.ppSecondary)
            .padding(.horizontal, PP.Space.s)
            .padding(.vertical, 3)
            .background(active ? (text == "On" ? Color.ppPrimary : Color.ppWell) : Color.clear)
    }
}

/// A plain switch row for settings: label and one sentence on the left, the stamp on the right.
struct SettingSwitch: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PP.Space.l) {
            VStack(alignment: .leading, spacing: PP.Space.xxs) {
                Text(title).font(.pp(PP.TypeScale.bodyMedium)).foregroundStyle(Color.ppPrimary)
                Text(detail).font(.pp(PP.TypeScale.caption)).foregroundStyle(Color.ppSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PP.Space.l)
            StampToggle(label: title, isOn: $isOn)
        }
    }
}

/// A bordered ink button. `prominent` fills it with ink.
struct InkButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.pp(PP.TypeScale.bodyMedium))
            .foregroundStyle(prominent ? Color.ppStock : Color.ppPrimary)
            .padding(.horizontal, PP.Space.m)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: PP.Radius.control)
                    .fill(prominent ? Color.ppPrimary : Color.ppCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: PP.Radius.control)
                    .strokeBorder(prominent ? Color.ppPrimary : Color.ppControl, lineWidth: PP.Stroke.hairline)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(Rectangle())
    }
}

/// A choice among a few options, drawn as a row of bordered cells; the chosen one is inked.
struct InkChoice<Value: Hashable>: View {
    let label: String
    let options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                let chosen = option.0 == selection
                Button {
                    withAnimation(PP.Motion.animation()) { selection = option.0 }
                } label: {
                    Text(option.1)
                        .font(.pp(chosen ? PP.TypeScale.bodyMedium : PP.TypeScale.body))
                        .foregroundStyle(chosen ? Color.ppStock : Color.ppPrimary)
                        .padding(.horizontal, PP.Space.m)
                        .padding(.vertical, 5)
                        .frame(maxHeight: .infinity)
                        .background(chosen ? Color.ppPrimary : Color.ppCard)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.1)
                .accessibilityAddTraits(chosen ? [.isSelected, .isButton] : .isButton)
                if index < options.count - 1 {
                    Rectangle().fill(Color.ppControl).frame(width: PP.Stroke.hairline)
                }
            }
        }
        .fixedSize()
        .overlay(RoundedRectangle(cornerRadius: PP.Radius.control).strokeBorder(Color.ppControl, lineWidth: PP.Stroke.hairline))
        .clipShape(RoundedRectangle(cornerRadius: PP.Radius.control))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A stepper for the text size: minus, the size in mono figures, plus.
struct SizeStepper: View {
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        HStack(spacing: 0) {
            step("−", by: -1, label: "Smaller")
            Text("\(Int(value)) pt")
                .font(.pp(PP.TypeScale.code))
                .monospacedDigit()
                .foregroundStyle(Color.ppPrimary)
                .frame(width: 52)
                .accessibilityHidden(true)
            step("+", by: 1, label: "Larger")
        }
        .padding(.vertical, 1)
        .background(Color.ppCard)
        .overlay(RoundedRectangle(cornerRadius: PP.Radius.control).strokeBorder(Color.ppControl, lineWidth: PP.Stroke.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Text size")
        .accessibilityValue("\(Int(value)) points")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + 1)
            case .decrement: value = max(range.lowerBound, value - 1)
            @unknown default: break
            }
        }
    }

    private func step(_ symbol: String, by delta: Double, label: String) -> some View {
        Button {
            value = min(range.upperBound, max(range.lowerBound, value + delta))
        } label: {
            Text(symbol)
                .font(.pp(PP.TypeScale.bodyMedium))
                .foregroundStyle(Color.ppPrimary)
                .frame(width: 28, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(delta < 0 ? value <= range.lowerBound : value >= range.upperBound)
        .accessibilityLabel(label)
    }
}

/// A small label in mono capitals with tracking, like a specimen sheet's catalogue number.
struct CatalogueLabel: View {
    let text: String
    var colour: Color = .ppRed
    var body: some View {
        Text(text.uppercased())
            .font(.pp(PP.TypeScale.label))
            .kerning(1.2)
            .foregroundStyle(colour)
    }
}

/// A one-point rule.
struct Rule: View {
    var colour: Color = .ppRule
    var body: some View { Rectangle().fill(colour).frame(height: PP.Stroke.hairline).accessibilityHidden(true) }
}
