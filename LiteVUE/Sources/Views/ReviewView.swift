import SwiftUI

/// Orange frames on the canvas: for what somebody else changed ("New", "Changed"), while it is being reviewed, and for
/// what the person marked, always, with their words. They never take a click and are not in exported pictures.
struct ReviewMarksView: View {
    @ObservedObject var viewModel: CanvasViewModel
    /// Links are marked under the lines, so their words stay readable; units above everything.
    let links: Bool

    @ViewBuilder var body: some View {
        let z = viewModel.zoomScale
        ForEach(viewModel.reviewMarks.filter { $0.isLink == links }) { mark in
            let isCurrent = viewModel.reviewStop.map(mark.stops.contains) ?? false
            let color = Color.orange.opacity(isCurrent ? 1 : 0.75)
            if mark.isLink, let curve = viewModel.document.links[mark.id].flatMap(viewModel.displayedGeometry)?.bezier {
                Path { path in
                    path.move(to: curve.p0 * z)
                    path.addCurve(to: curve.p3 * z, control1: curve.p1 * z, control2: curve.p2 * z)
                }
                .stroke(Color.orange.opacity(isCurrent ? 0.55 : 0.32), style: StrokeStyle(lineWidth: (isCurrent ? 10 : 7) * max(z, 0.5), lineCap: .round))
            } else if !mark.isLink {
                let frame = CGRect(x: mark.rect.minX * z, y: mark.rect.minY * z, width: mark.rect.width * z, height: mark.rect.height * z).insetBy(dx: -4, dy: -4)
                RoundedRectangle(cornerRadius: 10 * z + 4)
                    .stroke(color, lineWidth: isCurrent ? 3.5 : 2)
                    .frame(width: frame.width, height: frame.height)
                    .overlay(alignment: .topTrailing) {
                        // Starts at the corner and grows outwards: arrows arrive in the middle of a side
                        badge(mark.title, z).alignmentGuide(.trailing) { min($0.width - 6, 16) }.offset(y: -9)
                    }
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
        .allowsHitTesting(false)
        // The words of a marked link, beside its label
        if !links {
            ForEach(viewModel.reviewMarks.filter { $0.isLink && viewModel.document.links[$0.id]?.mark?.isEmpty == false }) { mark in
                let link = viewModel.document.links[mark.id], label = link?.label ?? ""
                let font = link.flatMap { viewModel.displayedGeometry(of: $0) }?.labelFontSize ?? 11
                let half = label.isEmpty ? 6 : GeometryMath.linkLabelSize(for: label, fontSize: font).width / 2
                badge(mark.title, z).offset(x: (mark.rect.minX + half) * z + 3, y: mark.rect.minY * z - 8).allowsHitTesting(false)
            }
        }
    }

    private func badge(_ words: String, _ z: CGFloat) -> some View {
        Text(words)
            .font(.system(size: min(11, max(8, 10 * z)), weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color(hex: "#C2570C")))
            .fixedSize()
    }
}

/// Above the status bar: a short message, and the changes to step through.
struct ReviewBar: View {
    @ObservedObject var viewModel: CanvasViewModel

    var body: some View {
        VStack(spacing: 8) {
            if let notice = viewModel.notice {
                Text(notice)
                    .font(.system(size: 11.5, weight: .medium))
                    .modifier(FloatingCapsule())
                    .transition(.opacity)
            }
            if viewModel.isReviewing, !viewModel.reviewStops.isEmpty {
                let stops = viewModel.reviewStops
                HStack(spacing: 10) {
                    Circle().fill(Color.orange).frame(width: 8, height: 8)
                    Text(viewModel.reviewStop.map { "\($0 + 1) of \(stops.count)" } ?? count(stops))
                        .font(.system(size: 11.5, weight: .bold).monospacedDigit())
                    step("chevron.left", "Previous", -1)
                    step("chevron.right", "Next", 1)
                    if let stop = viewModel.reviewStop, stops.indices.contains(stop) {
                        Text(stops[stop].sentences.joined(separator: "\n"))
                            .font(.system(size: 11.5))
                            .lineLimit(5)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 460, alignment: .leading)
                    }
                    Button("Done") { viewModel.endReview() }
                        .font(.system(size: 11.5, weight: .semibold))
                        .buttonStyle(.plain)
                        .foregroundColor(.blue)
                        .help("Close. Your own marks stay; Edit ▸ Undo takes changes back.")
                }
                .modifier(FloatingCapsule())
            }
        }
        .animation(.easeOut(duration: 0.15), value: viewModel.notice)
    }

    private func count(_ stops: [MapChanges.Change]) -> String {
        let marks = stops.filter { $0.kind == .marked }.count, changes = stops.count - marks
        return [(changes, "change"), (marks, "mark")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }.joined(separator: ", ")
    }

    private func step(_ icon: String, _ label: String, _ by: Int) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { viewModel.stepReview(by: by) }
        } label: {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).frame(width: 20, height: 20).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct FloatingCapsule: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 15).fill(Color(NSColor.windowBackgroundColor).opacity(0.95)))
            .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.primary.opacity(0.14), lineWidth: 0.5))
            .shadow(color: Color.black.opacity(0.12), radius: 6, y: 2)
    }
}
