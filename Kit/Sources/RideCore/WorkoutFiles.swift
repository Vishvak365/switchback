import Foundation

/// Imports Zwift `.zwo`, and the older `.erg` and `.mrc` text formats; exports `.zwo`.
public enum WorkoutFile {
    public enum ImportError: LocalizedError {
        case unsupported, empty
        public var errorDescription: String? {
            switch self { case .unsupported: "That file type isn't a workout. Use .zwo, .erg or .mrc."; case .empty: "No intervals were found in that file." }
        }
    }

    public static func load(_ data: Data, filename: String, ftp: Double) throws -> Workout {
        let ext = (filename as NSString).pathExtension.lowercased()
        let base = (filename as NSString).deletingPathExtension
        let w: Workout
        switch ext {
        case "zwo", "xml": w = try ZWOParser().parse(data, fallbackName: base)
        case "erg", "mrc": w = parseERG(String(decoding: data, as: UTF8.self), name: base, ftp: ftp, percent: ext == "mrc")
        default: throw ImportError.unsupported
        }
        guard w.duration > 0 else { throw ImportError.empty }
        return w
    }

    static func parseERG(_ text: String, name: String, ftp: Double, percent: Bool) -> Workout {
        var title = name, fileFTP = ftp, pts: [(Double, Double)] = [], inData = false, isPercent = percent
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces), up = line.uppercased()
            if up.hasPrefix("DESCRIPTION"), let v = line.split(separator: "=").last { title = v.trimmingCharacters(in: .whitespaces) }
            if up.hasPrefix("FTP"), let v = line.split(separator: "=").last.flatMap({ Double($0.trimmingCharacters(in: .whitespaces)) }), v > 0 { fileFTP = v }
            if up.contains("MINUTES"), up.contains("PERCENT") { isPercent = true }
            if up.contains("[COURSE DATA]") { inData = true; continue }
            if up.contains("[END COURSE DATA]") { inData = false }
            if inData {
                let c = line.split(whereSeparator: { $0 == "\t" || $0 == " " }).compactMap { Double($0) }
                if c.count >= 2 { pts.append((c[0] * 60, isPercent ? c[1] / 100 : c[1] / fileFTP)) }
            }
        }
        var steps: [WorkoutStep] = []
        for (a, b) in zip(pts, pts.dropFirst()) where b.0 - a.0 >= 1 {
            steps.append(.init(b.0 - a.0, abs(a.1 - b.1) < 0.005 ? .power(a.1) : .ramp(from: a.1, to: b.1)))
        }
        return Workout(name: title, category: .custom, blocks: steps.map { .init([$0]) })
    }

    public static func zwo(_ w: Workout) -> String {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: "\"", with: "&quot;") }
        func n(_ d: Double) -> String { String(format: "%.3f", d) }
        var o = "<workout_file>\n  <name>\(esc(w.name))</name>\n  <description>\(esc(w.summary))</description>\n  <sportType>bike</sportType>\n  <workout>\n"
        for s in w.flattened {
            let cad = s.cadence.map { " Cadence=\"\($0)\"" } ?? ""
            let text = s.note.map { "<textevent timeoffset=\"0\" message=\"\(esc($0))\"/>" } ?? ""
            let d = Int(s.seconds)
            switch s.target {
            case .power(let p): o += "    <SteadyState Duration=\"\(d)\" Power=\"\(n(p))\"\(cad)>\(text)</SteadyState>\n"
            case .ramp(let a, let b): o += "    <Ramp Duration=\"\(d)\" PowerLow=\"\(n(a))\" PowerHigh=\"\(n(b))\"\(cad)>\(text)</Ramp>\n"
            // Zwift has no heart-rate target, so write the expected power.
            case .heartRate: o += "    <SteadyState Duration=\"\(d)\" Power=\"\(n(s.intensity(at: 0)))\"\(cad)>\(text)</SteadyState>\n"
            case .free: o += "    <FreeRide Duration=\"\(d)\" FlatRoad=\"0\">\(text)</FreeRide>\n"
            }
        }
        return o + "  </workout>\n</workout_file>\n"
    }
}

private final class ZWOParser: NSObject, XMLParserDelegate {
    private var name = "", summary = "", text = "", blocks: [WorkoutBlock] = [], inWorkout = false

    func parse(_ data: Data, fallbackName: String) throws -> Workout {
        let p = XMLParser(data: data); p.delegate = self
        guard p.parse() || !blocks.isEmpty else { throw WorkoutFile.ImportError.unsupported }
        return Workout(name: name.isEmpty ? fallbackName : name, summary: summary, category: .custom, blocks: blocks)
    }
    func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes raw: [String: String]) {
        text = ""
        let a = Dictionary(raw.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { x, _ in x })
        func d(_ k: String...) -> Double? { k.lazy.compactMap { a[$0].flatMap(Double.init) }.first }
        if e.lowercased() == "workout" { inWorkout = true; return }
        guard inWorkout else { return }
        let cad = d("cadence").map { Int($0) }
        let dur = d("duration") ?? 0
        switch e.lowercased() {
        case "warmup", "cooldown", "ramp":
            // Cooldown lists its powers from high to low under Low/High; keep file order.
            let lo = d("powerlow", "power") ?? 0.5, hi = d("powerhigh", "power") ?? lo
            blocks.append(.init([.init(dur, .ramp(from: lo, to: hi), cadence: cad)]))
        case "steadystate", "solidstate":
            let p = d("power") ?? ((d("powerlow") ?? 0.6) + (d("powerhigh") ?? 0.6)) / 2
            blocks.append(.init([.init(dur, .power(p), cadence: cad)]))
        case "intervalst":
            let on = d("onpower") ?? ((d("poweronlow") ?? 1) + (d("poweronhigh") ?? 1)) / 2
            let off = d("offpower") ?? ((d("poweroffhigh") ?? 0.5) + (d("powerofflow") ?? 0.5)) / 2
            blocks.append(.init([.init(d("onduration") ?? 60, .power(on), cadence: cad),
                                 .init(d("offduration") ?? 60, .power(off), cadence: d("cadenceresting").map { Int($0) })], repeats: Int(d("repeat") ?? 1)))
        case "freeride", "maxeffort", "freeride2":
            blocks.append(.init([.init(dur, .free, cadence: cad)]))
        case "textevent":
            guard let m = a["message"], !blocks.isEmpty, blocks[blocks.count - 1].steps[0].note == nil else { return }
            blocks[blocks.count - 1].steps[0].note = m
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters s: String) { text += s }
    func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch e.lowercased() { case "name": if name.isEmpty { name = t }; case "description": summary = t; case "workout": inWorkout = false; default: break }
        text = ""
    }
}
