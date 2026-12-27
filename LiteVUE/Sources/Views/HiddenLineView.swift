import SwiftUI

/// The parts of a line that units lie over: the same curve shown through them, a thin half-transparent line with dots.
struct HiddenLineView: View {
    let line: RenderableLink
    let source: NodeModel
    let target: NodeModel
    let isSelected: Bool
    let zoom: CGFloat

    var body: some View {
        let curve = LinkGeometry(line, source: source, target: target).bezier
        ZStack(alignment: .topLeading) {
            stroke(path(curve, onDark: false), isSelected ? Color.blue : Color(hex: line.link.strokeColorHex))
            stroke(path(curve, onDark: true), Color(hex: HiddenLineStyle.colorOnDark))
        }
        .allowsHitTesting(false)
    }

    private func path(_ curve: CubicBezier, onDark: Bool) -> Path {
        Path { path in
            for hidden in line.hidden where hidden.isOnDark == onDark {
                let part = curve.part(hidden.range)
                path.move(to: part.p0 * zoom)
                path.addCurve(to: part.p3 * zoom, control1: part.p1 * zoom, control2: part.p2 * zoom)
            }
        }
    }

    private func stroke(_ path: Path, _ color: Color) -> some View {
        let width = line.link.strokeWidth * zoom, dash = HiddenLineStyle.dash * zoom
        return path.stroke(color.opacity(HiddenLineStyle.opacity), lineWidth: width * HiddenLineStyle.width)
            .overlay(path.stroke(color, style: StrokeStyle(lineWidth: width * HiddenLineStyle.dotWidth, dash: [dash, dash])))
    }
}
