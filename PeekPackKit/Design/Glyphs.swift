import AppKit
import SwiftUI

/// PeekPack's own small glyphs, drawn on a 16-point grid with one 1.5-point stroke, square caps.
/// Used instead of SF Symbols in the app's windows and previews.
public enum Glyph: String, CaseIterable, Sendable {
    case folder, file, lock, chevronRight, chevronDown, drop, check, warning, eye, gear, grid, table, braces, archive, text, page, open, external

    /// The glyph's strokes in a 16 × 16 box (origin top left).
    public func path(in rect: CGRect) -> CGPath {
        let s = min(rect.width, rect.height) / 16
        let ox = rect.minX + (rect.width - 16 * s) / 2
        let oy = rect.minY + (rect.height - 16 * s) / 2
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        let path = CGMutablePath()
        func line(_ pts: [(CGFloat, CGFloat)], close: Bool = false) {
            guard let first = pts.first else { return }
            path.move(to: p(first.0, first.1))
            for pt in pts.dropFirst() { path.addLine(to: p(pt.0, pt.1)) }
            if close { path.closeSubpath() }
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            path.addRect(CGRect(x: ox + x * s, y: oy + y * s, width: w * s, height: h * s))
        }
        switch self {
        case .folder:
            line([(1.5, 3.5), (6, 3.5), (7.5, 5), (14.5, 5), (14.5, 13), (1.5, 13)], close: true)
        case .file:
            line([(3.5, 1.5), (9.5, 1.5), (12.5, 4.5), (12.5, 14.5), (3.5, 14.5)], close: true)
            line([(9.5, 1.5), (9.5, 4.5), (12.5, 4.5)])
        case .page:
            box(3.5, 1.5, 9, 13)
            line([(5.5, 5), (10.5, 5)]); line([(5.5, 8), (10.5, 8)]); line([(5.5, 11), (8.5, 11)])
        case .lock:
            box(3.5, 7.5, 9, 7)
            path.move(to: p(5.5, 7.5))
            path.addLine(to: p(5.5, 5))
            path.addArc(center: p(8, 5), radius: 2.5 * s, startAngle: .pi, endAngle: 0, clockwise: false)
            path.addLine(to: p(10.5, 7.5))
        case .chevronRight: line([(6, 3.5), (10.5, 8), (6, 12.5)])
        case .chevronDown: line([(3.5, 6), (8, 10.5), (12.5, 6)])
        case .drop:
            line([(8, 1.5), (8, 10)]); line([(4.5, 6.5), (8, 10), (11.5, 6.5)])
            line([(2, 11), (2, 14.5), (14, 14.5), (14, 11)])
        case .check: line([(3, 8.5), (6.5, 12), (13, 4.5)])
        case .warning:
            line([(8, 1.5), (14.5, 14), (1.5, 14)], close: true)
            line([(8, 6), (8, 9.5)]); line([(8, 11.5), (8, 12.2)])
        case .eye:
            path.move(to: p(1.5, 8))
            path.addQuadCurve(to: p(14.5, 8), control: p(8, 1))
            path.addQuadCurve(to: p(1.5, 8), control: p(8, 15))
            path.addEllipse(in: CGRect(x: ox + 6 * s, y: oy + 6 * s, width: 4 * s, height: 4 * s))
        case .gear:
            path.addEllipse(in: CGRect(x: ox + 5 * s, y: oy + 5 * s, width: 6 * s, height: 6 * s))
            for k in 0..<8 {
                let a = CGFloat(k) * .pi / 4
                path.move(to: CGPoint(x: ox + (8 + cos(a) * 3) * s, y: oy + (8 + sin(a) * 3) * s))
                path.addLine(to: CGPoint(x: ox + (8 + cos(a) * 6.5) * s, y: oy + (8 + sin(a) * 6.5) * s))
            }
        case .grid:
            box(1.5, 1.5, 5.5, 5.5); box(9, 1.5, 5.5, 5.5); box(1.5, 9, 5.5, 5.5); box(9, 9, 5.5, 5.5)
        case .table:
            box(1.5, 2.5, 13, 11)
            line([(1.5, 6), (14.5, 6)]); line([(6, 2.5), (6, 13.5)])
        case .braces:
            path.move(to: p(6, 2)); path.addQuadCurve(to: p(4, 4), control: p(4, 2)); path.addLine(to: p(4, 6.5))
            path.addQuadCurve(to: p(2, 8), control: p(4, 8)); path.addQuadCurve(to: p(4, 9.5), control: p(4, 8))
            path.addLine(to: p(4, 12)); path.addQuadCurve(to: p(6, 14), control: p(4, 14))
            path.move(to: p(10, 2)); path.addQuadCurve(to: p(12, 4), control: p(12, 2)); path.addLine(to: p(12, 6.5))
            path.addQuadCurve(to: p(14, 8), control: p(12, 8)); path.addQuadCurve(to: p(12, 9.5), control: p(12, 8))
            path.addLine(to: p(12, 12)); path.addQuadCurve(to: p(10, 14), control: p(12, 14))
        case .archive:
            box(1.5, 2.5, 13, 3.5)
            line([(2.5, 6), (2.5, 13.5), (13.5, 13.5), (13.5, 6)])
            line([(6.5, 9), (9.5, 9)])
        case .text:
            line([(2, 3.5), (14, 3.5)]); line([(2, 7), (14, 7)]); line([(2, 10.5), (14, 10.5)]); line([(2, 14), (9, 14)])
        case .open:
            line([(2, 4.5), (2, 13.5), (14, 13.5), (14, 6.5), (7.5, 6.5), (6, 4.5)], close: true)
        case .external:
            line([(9, 2), (14, 2), (14, 7)]); line([(14, 2), (7.5, 8.5)])
            line([(11.5, 9.5), (11.5, 14), (2, 14), (2, 4.5), (6.5, 4.5)])
        }
        return path
    }

    /// An image for AppKit views, stroked in a (dynamic) colour.
    public func image(size: CGFloat = 16, colour: NSColor = PP.Ink.secondary, weight: CGFloat = PP.Stroke.ink) -> NSImage {
        let glyph = self
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(glyph.path(in: rect))
            context.setStrokeColor(colour.cgColor)
            context.setLineWidth(weight * size / 16)
            context.setLineCap(.square)
            context.setLineJoin(.miter)
            context.strokePath()
            return true
        }
        image.accessibilityDescription = rawValue
        return image
    }
}

/// A glyph as a SwiftUI view.
public struct GlyphView: View {
    let glyph: Glyph
    let size: CGFloat
    let colour: Color

    public init(_ glyph: Glyph, size: CGFloat = 16, colour: Color = .ppSecondary) {
        self.glyph = glyph
        self.size = size
        self.colour = colour
    }

    public var body: some View {
        GlyphShape(glyph: glyph)
            .stroke(colour, style: StrokeStyle(lineWidth: PP.Stroke.ink * size / 16, lineCap: .square, lineJoin: .miter))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct GlyphShape: Shape {
    let glyph: Glyph
    func path(in rect: CGRect) -> Path { Path(glyph.path(in: rect)) }
}
