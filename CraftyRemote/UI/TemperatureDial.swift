import SwiftUI
import UIKit

/// Circular 270° temperature ring. Filled arc = current temperature (cool → warm gradient),
/// knob = target temperature (draggable).
struct TemperatureDial: View {
    var current: Double?
    var target: Int
    var isHeating: Bool
    var isReady: Bool
    var isEnabled: Bool
    var onDrag: (Int) -> Void
    var onCommit: (Int) -> Void

    private let range = CraftyProtocol.targetRange
    private let sweep: Double = 270
    private let startAngle: Double = 135
    private let lineWidth: CGFloat = 22

    @State private var lastDragValue: Int?

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = (size - lineWidth) / 2 - 8
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)

            ZStack {
                ring(radius: radius)
                knob(radius: radius)
                    .position(point(for: fraction(Double(target)), radius: radius, center: center))
                centerLabel
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        guard isEnabled, let v = temperature(at: value.location, center: center) else { return }
                        if let last = lastDragValue, abs(v - last) > (range.upperBound - range.lowerBound) / 2 {
                            return  // ignore jumps across the gap at the bottom
                        }
                        lastDragValue = v
                        onDrag(v)
                    }
                    .onEnded { _ in
                        if isEnabled, let v = lastDragValue { onCommit(v) }
                        lastDragValue = nil
                    }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Zieltemperatur")
        .accessibilityValue("\(target) Grad")
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            switch direction {
            case .increment: onCommit(min(target + 1, range.upperBound))
            case .decrement: onCommit(max(target - 1, range.lowerBound))
            @unknown default: break
            }
        }
    }

    // MARK: Parts

    private func ring(radius: CGFloat) -> some View {
        let gradient = AngularGradient(
            colors: [Color(red: 0.25, green: 0.6, blue: 1.0), Color(red: 1.0, green: 0.78, blue: 0.2),
                     Color(red: 0.98, green: 0.45, blue: 0.09), Color(red: 0.9, green: 0.2, blue: 0.15)],
            center: .center, startAngle: .degrees(0), endAngle: .degrees(sweep))
        let currentFraction = current.map { fraction($0) } ?? 0

        return ZStack {
            Circle()
                .trim(from: 0, to: sweep / 360)
                .stroke(Color.secondary.opacity(0.15), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            Circle()
                .trim(from: 0, to: sweep / 360 * currentFraction)
                .stroke(isReady ? AnyShapeStyle(Color.green) : AnyShapeStyle(gradient),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .animation(.easeOut(duration: 0.4), value: currentFraction)
        }
        .frame(width: radius * 2, height: radius * 2)
        .rotationEffect(.degrees(startAngle))
    }

    private func knob(radius: CGFloat) -> some View {
        Circle()
            .fill(Color(.systemBackground))
            .overlay(Circle().stroke(isReady ? Color.green : Color.accentColor, lineWidth: 5))
            .frame(width: lineWidth + 12, height: lineWidth + 12)
            .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
    }

    private var centerLabel: some View {
        VStack(spacing: 4) {
            Text(current.map { "\(Int($0.rounded()))°" } ?? "–")
                .font(.system(size: 72, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text("Ziel \(target) °C")
                .font(.system(.title3, design: .rounded).weight(.medium))
                .foregroundStyle(isReady ? Color.green : Color.accentColor)
                .monospacedDigit()
            Text(stateText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var stateText: String {
        if isReady { return "Bereit" }
        if isHeating { return "Heizt auf …" }
        return "Heizung aus"
    }

    // MARK: Geometry

    private func fraction(_ value: Double) -> Double {
        let span = Double(range.upperBound - range.lowerBound)
        return min(max((value - Double(range.lowerBound)) / span, 0), 1)
    }

    private func point(for fraction: Double, radius: CGFloat, center: CGPoint) -> CGPoint {
        let angle = (startAngle + sweep * fraction) * .pi / 180
        return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }

    private func temperature(at location: CGPoint, center: CGPoint) -> Int? {
        let dx = location.x - center.x, dy = location.y - center.y
        guard dx * dx + dy * dy > 400 else { return nil }  // ignore touches near the centre
        var degrees = atan2(dy, dx) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        var relative = (degrees - startAngle).truncatingRemainder(dividingBy: 360)
        if relative < 0 { relative += 360 }
        if relative > sweep {
            relative = relative > sweep + (360 - sweep) / 2 ? 0 : sweep  // snap gap to nearest end
        }
        let span = Double(range.upperBound - range.lowerBound)
        return range.lowerBound + Int((relative / sweep * span).rounded())
    }
}

#Preview {
    TemperatureDial(current: 150, target: 185, isHeating: true, isReady: false, isEnabled: true,
                    onDrag: { _ in }, onCommit: { _ in })
        .padding()
}
