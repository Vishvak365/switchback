import RideCore
import SwiftUI

/// The look: television race graphics. Flat plates, tight condensed numerals, one yellow.
enum Ink {
    static let slate = Color(red: 0.055, green: 0.075, blue: 0.082), plate = Color(red: 0.085, green: 0.110, blue: 0.118), raised = Color(red: 0.125, green: 0.155, blue: 0.165), rule = Color.white.opacity(0.10)
    static let chalk = Color(red: 0.955, green: 0.945, blue: 0.915), dim = Color(red: 0.955, green: 0.945, blue: 0.915).opacity(0.62), sign = Color(red: 1.0, green: 0.775, blue: 0.16), heart = Color(red: 0.965, green: 0.36, blue: 0.34), good = Color(red: 0.44, green: 0.80, blue: 0.56), ghost = Color(red: 0.55, green: 0.78, blue: 0.95)
    static func zone(_ z: PowerZone) -> Color { [Color(white: 0.62), Color(red: 0.32, green: 0.62, blue: 0.90), Color(red: 0.36, green: 0.74, blue: 0.48), Color(red: 0.96, green: 0.78, blue: 0.24), Color(red: 0.95, green: 0.53, blue: 0.22), Color(red: 0.88, green: 0.29, blue: 0.27), Color(red: 0.70, green: 0.34, blue: 0.78)][z.rawValue - 1] }
    static func heartZone(_ z: Int) -> Color { [Color(white: 0.5), Color(white: 0.66), Color(red: 0.32, green: 0.62, blue: 0.90), Color(red: 0.36, green: 0.74, blue: 0.48), Color(red: 0.95, green: 0.53, blue: 0.22), Color(red: 0.88, green: 0.29, blue: 0.27)][min(max(z, 0), 5)] }
}
extension Font {
    static func figure(_ s: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: s, weight: w).width(.condensed).monospacedDigit() }
    static func label(_ s: CGFloat = 13, _ w: Font.Weight = .medium) -> Font { .system(size: s, weight: w) }
    static func title(_ s: CGFloat = 30) -> Font { .system(size: s, weight: .bold).width(.condensed) }
}
enum Say {
    static func clock(_ s: Double) -> String { let t = Int(max(s, 0).rounded()); return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60) }
    static func minutes(_ s: Double) -> String { let m = Int((s / 60).rounded()); return m >= 60 ? (m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min") : "\(m) min" }
    static func km(_ m: Double, _ u: UnitSystem, _ digits: Int = 1) -> String { String(format: "%.\(digits)f %@", u == .metric ? m / 1000 : m / 1609.344, u == .metric ? "km" : "mi") }
    static func speed(_ v: Double, _ u: UnitSystem) -> String { String(format: "%.1f", v * (u == .metric ? 3.6 : 2.23694)) }
    static func height(_ m: Double, _ u: UnitSystem) -> String { u == .metric ? "\(Int(m.rounded())) m" : "\(Int((m * 3.28084).rounded())) ft" }
    static func gap(_ s: Double) -> String { abs(s) < 60 ? String(format: "%+.0f s", s) : (s < 0 ? "−" : "+") + clock(abs(s)) }
}
/// The one main action on a screen.
struct MainButton: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.font(.label(16, .bold)).foregroundStyle(Ink.slate).padding(.horizontal, 22).frame(minHeight: 46).background(Ink.sign.opacity(c.isPressed ? 0.8 : 1)).clipShape(.rect(cornerRadius: 4)).contentShape(.rect) } }
struct PlainPlate: ButtonStyle { var on = false; func makeBody(configuration c: Configuration) -> some View { c.label.font(.label(14, .semibold)).foregroundStyle(on ? Ink.slate : Ink.chalk).padding(.horizontal, 14).frame(minHeight: 40).background(on ? Ink.chalk : c.isPressed ? Ink.rule : Ink.raised).clipShape(.rect(cornerRadius: 4)).contentShape(.rect) } }
/// A row of choices; exactly one is on.
struct Choice<T: Hashable>: View { var options: [(T, String)]; @Binding var value: T
    var body: some View { HStack(spacing: 2) { ForEach(options, id: \.0) { o in Button(o.1) { value = o.0 }.buttonStyle(.plain).font(.label(14, .semibold)).foregroundStyle(value == o.0 ? Ink.slate : Ink.chalk).lineLimit(1).fixedSize().padding(.horizontal, 8).frame(minHeight: 36).frame(maxWidth: .infinity).background(value == o.0 ? Ink.chalk : .clear).clipShape(.rect(cornerRadius: 3)).accessibilityAddTraits(value == o.0 ? .isSelected : []) } }.padding(2).background(Ink.raised).clipShape(.rect(cornerRadius: 5)) } }
/// A workout as a skyline of zones.
struct WorkoutShape: View { var steps: [WorkoutStep]; var progress: Double? = nil
    var body: some View { Canvas { g, s in let total = max(steps.reduce(0) { $0 + $1.seconds }, 1); var x = 0.0
        for st in steps { let w = st.seconds / total * s.width, a = min(st.intensity(at: 0) / 1.3, 1), b = min(st.intensity(at: st.seconds) / 1.3, 1); var p = Path(); p.move(to: .init(x: x, y: s.height)); p.addLine(to: .init(x: x, y: s.height * (1 - a))); p.addLine(to: .init(x: x + max(w - 1, 0.6), y: s.height * (1 - b))); p.addLine(to: .init(x: x + max(w - 1, 0.6), y: s.height)); p.closeSubpath(); var c = Ink.zone(.zone(watts: (st.intensity(at: 0) + st.intensity(at: st.seconds)) / 2, ftp: 1)); if case .heartRate = st.target { c = Ink.heart }; let past = progress.map { x + w <= $0 * s.width } ?? false; g.fill(p, with: .color(c.opacity(past ? 0.35 : 1))); x += w }
        if let progress { g.fill(Path(CGRect(x: progress * s.width - 1, y: 0, width: 2, height: s.height)), with: .color(Ink.chalk)) } }.accessibilityHidden(true) } }
/// The shape of a road's climbs.
struct RoadShape: View { var heights: [Double]; var here: Double? = nil; var tint = Ink.chalk
    var body: some View { Canvas { g, s in guard let lo = heights.min(), let hi = heights.max(), heights.count > 1 else { return }; let span = max(hi - lo, 60); func pt(_ i: Int) -> CGPoint { .init(x: Double(i) / Double(heights.count - 1) * s.width, y: s.height * (0.94 - 0.86 * (heights[i] - lo) / span)) }; var line = Path(); line.move(to: pt(0)); for i in 1..<heights.count { line.addLine(to: pt(i)) }; var fill = line; fill.addLine(to: .init(x: s.width, y: s.height)); fill.addLine(to: .init(x: 0, y: s.height)); fill.closeSubpath(); g.fill(fill, with: .color(tint.opacity(0.16))); if let here { var c = g; c.clip(to: Path(CGRect(x: 0, y: 0, width: here * s.width, height: s.height))); c.fill(fill, with: .color(Ink.sign.opacity(0.75))) }; g.stroke(line, with: .color(tint.opacity(0.9)), lineWidth: 1.5); if let here { let p = pt(min(heights.count - 1, max(0, Int(here * Double(heights.count - 1))))); g.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(Ink.sign)) } }.accessibilityHidden(true) } }
