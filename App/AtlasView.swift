import RideCore
import SwiftUI

/// Postcards that ship with the app, one for each place.
struct PlacePicture: View { let id: String; static let folder = Bundle.main.url(forResource: "Assets", withExtension: nil)?.appending(path: "places")
    var body: some View { Color.clear.overlay { if let u = Self.folder?.appending(path: id + ".jpg"), let i = Pictures.load(u) { Image(decorative: i, scale: 1).resizable().aspectRatio(contentMode: .fill) } else { Ink.raised } }.clipped() } }
struct Postcard: View { let place: Place, found: Bool; var where_: String? = nil
    var body: some View { VStack(alignment: .leading, spacing: 7) { ZStack { if found { PlacePicture(id: place.id) } else { Ink.slate; Image(systemName: "binoculars").font(.system(size: 24)).foregroundStyle(Ink.dim) } }.aspectRatio(1.5, contentMode: .fit).clipShape(.rect(cornerRadius: 3))
        Text(found ? place.name : where_ ?? "Not found yet").font(.label(14, .bold)); Text(found ? place.note : place.when == .any ? "Ride past it to find it." : place.when.hint + ".").font(.label(13)).foregroundStyle(found ? Ink.dim : place.when == .any ? Ink.dim : Ink.sign).fixedSize(horizontal: false, vertical: true) }.accessibilityElement(children: .combine) } }

/// The whole island. It is a blank sheet until you ride it.
struct AtlasView: View {
    @Environment(AppModel.self) private var app; @State private var picked: String?; @State private var zoom = 1.0; @State private var pan = CGSize.zero; @State private var startZoom = 1.0; @State private var startPan = CGSize.zero; @State private var listing = false
    var body: some View { GeometryReader { g in let wide = g.size.width > 900, side: CGFloat = wide ? 400 : g.size.width
        if wide { HStack(spacing: 0) { map(CGSize(width: g.size.width - side, height: g.size.height)); panel.frame(width: side) } } else { VStack(spacing: 0) { map(CGSize(width: g.size.width, height: g.size.height * 0.52)); panel } } }
        .background(Ink.slate).foregroundStyle(Ink.chalk).onFilm("atlas") { v in let q = v.split(separator: ",").compactMap { Double($0) }; if q.count == 4 { let z = zoom, p = pan, t0 = CACurrentMediaTime(); Task { while true { let u = min((CACurrentMediaTime() - t0) * Rehearsal.rate / q[3], 1), e = u * u * (3 - 2 * u); zoom = z + (q[0] - z) * e; pan = .init(width: p.width + (q[1] - p.width) * e, height: p.height + (q[2] - p.height) * e); if u >= 1 { break }; try? await Task.sleep(for: .milliseconds(8)) } } } else { withAnimation(.easeOut(duration: 0.4)) { picked = v.isEmpty ? nil : v } } }.onAppear { picked = app.road.flatMap { r in Atlas.spots.contains { $0.id == r.id } ? r.id : nil } }
        .sheet(isPresented: $listing) { RoadsView { app.road = $0; app.screen = .home; listing = false }.frame(minWidth: 340, minHeight: 520) } }

    private func map(_ s: CGSize) -> some View {
        let w: CGFloat = max(s.width, s.height * 4 / 3) * zoom, h: CGFloat = w * 0.75; let mx: CGFloat = max((w - s.width) / 2, 0), my: CGFloat = max((h - s.height) / 2, 0); let p = CGSize(width: min(max(pan.width, -mx), mx), height: min(max(pan.height, -my), my)); let o = CGPoint(x: (s.width - w) / 2 + p.width, y: (s.height - h) / 2 + p.height)
        return IslandCanvas(atlas: app.atlas, picked: picked, rect: CGRect(origin: o, size: .init(width: w, height: h))).frame(width: s.width, height: s.height).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 6).onChanged { pan = .init(width: startPan.width + $0.translation.width, height: startPan.height + $0.translation.height) }.onEnded { _ in pan = p; startPan = p })
            .simultaneousGesture(MagnifyGesture().onChanged { zoom = min(max(startZoom * $0.magnification, 1), 5) }.onEnded { _ in startZoom = zoom })
            .simultaneousGesture(SpatialTapGesture().onEnded { t in picked = nearest(CGPoint(x: (t.location.x - o.x) / w, y: (t.location.y - o.y) / h)) })
            .overlay(alignment: .bottomTrailing) { HStack(spacing: 6) { Button { step(1 / 1.6) } label: { Image(systemName: "minus") }.accessibilityLabel("Zoom out"); Button { step(1.6) } label: { Image(systemName: "plus") }.accessibilityLabel("Zoom in") }.buttonStyle(PlainPlate()).padding(16) }
            .overlay(alignment: .topLeading) { HStack(alignment: .firstTextBaseline, spacing: 22) { count("\(app.atlas.ridden)", "of \(Atlas.spots.count) roads"); count("\(app.atlas.found.count)", "of \(Atlas.places.count) places"); count("\(Int((app.atlas.share * 100).rounded(.down)))%", "mapped") }.padding(.horizontal, 16).padding(.vertical, 9).plate().padding(16) }
            .clipped().accessibilityElement(children: .contain).accessibilityLabel("Map of the island")
    }
    private func nearest(_ q: CGPoint) -> String? {
        var best = 0.03 / zoom + 0.004, id: String?
        for s in Atlas.spots { let pts = app.atlas.isOpen(s.id) ? IslandCanvas.shape(s) : [CGPoint(x: s.x, y: s.y)]; for p in pts { let d = hypot(p.x - q.x, (p.y - q.y) * 0.75); if d < best { best = d; id = s.id } } }
        return id
    }
    private func step(_ k: Double) { withAnimation(.easeOut(duration: 0.25)) { let z = min(max(zoom * k, 1), 5); pan = .init(width: pan.width * z / zoom, height: pan.height * z / zoom); zoom = z }; startZoom = zoom; startPan = pan }
    private func count(_ a: String, _ b: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 6) { Text(a).font(.figure(24, .bold)); Text(b).font(.label(13)).foregroundStyle(Ink.dim) } }

    private var panel: some View { ScrollView { VStack(alignment: .leading, spacing: 22) { if let r = picked.flatMap(RouteLibrary.find) { road(r) } else { overview } }.frame(maxWidth: .infinity, alignment: .leading).padding(22) }.background(Ink.plate) }
    @ViewBuilder private var overview: some View {
        VStack(alignment: .leading, spacing: 6) { Text("The island").font(.title(32)); Text("Every kilometre you ride draws a piece of it. Ride half of a road and it leads you to the next.").font(.label(15)).foregroundStyle(Ink.dim).fixedSize(horizontal: false, vertical: true) }
        let hunt = app.atlas.hunt(); if !hunt.isEmpty { VStack(alignment: .leading, spacing: 10) { Text("Look for these this week").font(.label(16, .bold)); ForEach(hunt, id: \.place.id) { h in let done = app.atlas.found[h.place.id] != nil; Button { picked = h.route.id } label: { HStack(spacing: 12) { ZStack { if done { PlacePicture(id: h.place.id) } else { Ink.slate; Image(systemName: "binoculars").foregroundStyle(Ink.dim) } }.frame(width: 78, height: 52).clipShape(.rect(cornerRadius: 3)); VStack(alignment: .leading, spacing: 2) { Text(h.place.name).font(.label(15, .semibold)); Text(done ? "Found on \(h.route.name)" : "\(h.route.name)" + (h.place.when == .any ? "" : ". " + h.place.when.hint)).font(.label(13)).foregroundStyle(done ? Ink.good : Ink.dim).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 0) }.contentShape(.rect) }.buttonStyle(.plain) } } }
        VStack(alignment: .leading, spacing: 8) { Text("Other roads").font(.label(16, .bold)); HStack { Button("Today’s road") { app.road = nil; app.screen = .home }.buttonStyle(PlainPlate()); Button("Surprise me") { surprise() }.buttonStyle(PlainPlate()) }; HStack { Button("List, import or make a road") { listing = true }.buttonStyle(PlainPlate()); Button("Real roads") { app.screen = .real }.buttonStyle(PlainPlate()) } }
        let f = app.atlas.found.sorted { $0.value > $1.value }.compactMap { k in Atlas.places.first { $0.place.id == k.key } }; if !f.isEmpty { VStack(alignment: .leading, spacing: 10) { Text("Your postcards").font(.label(16, .bold)); LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], alignment: .leading, spacing: 16) { ForEach(f, id: \.place.id) { x in Button { picked = x.route.id } label: { Postcard(place: x.place, found: true) }.buttonStyle(.plain) } } } }
    }
    /// An open road you have ridden least.
    private func surprise() { let open = RouteLibrary.all.filter { app.atlas.isOpen($0.id) }, least = open.map { app.atlas.seen[$0.id] ?? 0 }.min() ?? 0; app.road = open.filter { (app.atlas.seen[$0.id] ?? 0) <= least + 0.25 }.randomElement(); app.screen = .home }
    @ViewBuilder private func road(_ r: Route) -> some View { let open = app.atlas.isOpen(r.id), u = app.profile.units
        Button { picked = nil } label: { Label("The island", systemImage: "chevron.left").font(.label(14, .semibold)).foregroundStyle(Ink.dim).contentShape(.rect) }.buttonStyle(.plain)
        if open {
            RoadPicture(route: r).frame(height: 170).clipShape(.rect(cornerRadius: 3))
            VStack(alignment: .leading, spacing: 5) { Text(r.name).font(.title(32)); Text("\(r.biome.title), \(Say.km(r.length, u)), \(Say.height(r.ascent, u)) of climbing").font(.figure(16)).foregroundStyle(Ink.dim); Text(r.blurb).font(.label(15)).fixedSize(horizontal: false, vertical: true) }
            RoadShape(heights: r.profile(samples: 120)).frame(height: 56)
            Button("Ride this road") { app.road = r; app.screen = .home }.buttonStyle(MainButton())
            let seen = app.atlas.seen[r.id] ?? 0; Text(seen == 0 ? "You haven’t ridden it yet." : seen > 0.99 ? "You have ridden all of it." : "You have ridden \(Int(seen * 100))% of it.").font(.label(14)).foregroundStyle(Ink.dim)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12, alignment: .top), GridItem(.flexible(), alignment: .top)], alignment: .leading, spacing: 16) { ForEach(r.places) { p in Postcard(place: p, found: app.atlas.found[p.id] != nil, where_: "Near \(Say.km((p.at * r.length / 1000).rounded() * 1000, u, 0))") } }
            let next = (Atlas.spots.first { $0.id == r.id }?.opens ?? []).filter { !app.atlas.isOpen($0) }; if !next.isEmpty { Text("Ride half of it to open \(next.count == 1 ? "another road" : "\(next.count) more roads").").font(.label(14, .semibold)).foregroundStyle(Ink.sign) }
        } else { let by = Atlas.way(to: r.id).flatMap(RouteLibrary.find)
            Text("A road you’ve only heard of").font(.title(28)).fixedSize(horizontal: false, vertical: true); Text(r.blurb).font(.label(16)).fixedSize(horizontal: false, vertical: true)
            if let by { Text("It starts from \(app.atlas.isOpen(by.id) ? by.name : "a road you haven’t found yet"). Ride half of that and you’ll reach it.").font(.label(15)).foregroundStyle(Ink.dim).fixedSize(horizontal: false, vertical: true); if app.atlas.isOpen(by.id) { Button("Show \(by.name)") { picked = by.id }.buttonStyle(PlainPlate()) } } }
    }
}

struct IslandCanvas: View { let atlas: Atlas, picked: String?, rect: CGRect
    static let folder = Bundle.main.url(forResource: "Assets", withExtension: nil)?.appending(path: "atlas"); private static var shapes: [String: [CGPoint]] = [:]
    /// A road as it lies on the map, 0 to 1 both ways.
    static func shape(_ s: Atlas.Spot) -> [CGPoint] { if let c = shapes[s.id] { return c }; guard let r = RouteLibrary.find(s.id) else { return [] }; let p = r.positions, xs = p.map(\.x), zs = p.map(\.z), x0 = xs.min() ?? 0, x1 = xs.max() ?? 1, z0 = zs.min() ?? 0, z1 = zs.max() ?? 1, k = s.width / max(x1 - x0, z1 - z0); let n = 240, o = (0...n).map { i in let q = p[min(i * p.count / n, p.count - 1)]; return CGPoint(x: s.x + (q.x - (x0 + x1) / 2) * k, y: s.y + (q.z - (z0 + z1) / 2) * k * 4 / 3) }; shapes[s.id] = o; return o }
    private static func image(_ n: String) -> Image? { folder.flatMap { Pictures.load($0.appending(path: n + ".jpg")) }.map { Image(decorative: $0, scale: 1) } }
    var body: some View { let w = rect.width; Canvas { g, _ in func at(_ p: CGPoint) -> CGPoint { .init(x: rect.minX + p.x * rect.width, y: rect.minY + p.y * rect.height) }
        if let b = Self.image("blank") { g.draw(b, in: rect) }; guard let colour = Self.image("atlas") else { return }
        // Roads you may ride glow faintly through the paper; what you have ridden is in full colour.
        g.drawLayer { l in l.opacity = 0.30; l.clipToLayer { m in m.addFilter(.blur(radius: w * 0.018)); for s in Atlas.spots where atlas.isOpen(s.id) { blob(m, Self.shape(s).map(at), w * 0.022) } }; l.draw(colour, in: rect) }
        g.drawLayer { l in l.clipToLayer { m in m.addFilter(.blur(radius: w * 0.012)); for s in Atlas.spots { guard let b = atlas.bins[s.id] else { continue }; let p = Self.shape(s); blob(m, p.enumerated().filter { b[min($0.offset * b.count / p.count, b.count - 1)] }.map { at($0.element) }, w * 0.036) } }; l.draw(colour, in: rect) }
        for s in Atlas.spots { let p = Self.shape(s).map(at), on = s.id == picked, loop = RouteLibrary.find(s.id)?.isLoop ?? false; guard atlas.isOpen(s.id) else {
                let c = at(.init(x: s.x, y: s.y)); g.draw(Text("?").font(.title(on ? 26 : 19)).foregroundStyle(on ? Ink.sign : Ink.dim), at: c); continue }
            var line = Path(); line.addLines(p); if loop { line.closeSubpath() }; let k = max(w / 1400, 0.7); g.stroke(line, with: .color(Ink.slate.opacity(0.75)), style: .init(lineWidth: (on ? 7 : 5) * k, lineCap: .round, lineJoin: .round)); g.stroke(line, with: .color(on ? Ink.sign : Ink.chalk.opacity(0.75)), style: .init(lineWidth: (on ? 3 : 1.6) * k, lineCap: .round, lineJoin: .round, dash: on ? [] : [4 * k, 4 * k]))
            if let b = atlas.bins[s.id], !on { var done = Path(); for i in 1..<p.count where b[min(i * b.count / p.count, b.count - 1)] { done.move(to: p[i - 1]); done.addLine(to: p[i]) }; g.stroke(done, with: .color(Ink.chalk), style: .init(lineWidth: 2.4 * k, lineCap: .round)) }
            if let r = RouteLibrary.find(s.id) { for q in r.places where atlas.found[q.id] != nil { let c = p[min(Int(q.at * Double(p.count - 1)), p.count - 1)], d = 5 * k; g.fill(Path(ellipseIn: CGRect(x: c.x - d - 1.5, y: c.y - d - 1.5, width: d * 2 + 3, height: d * 2 + 3)), with: .color(Ink.slate)); g.fill(Path(ellipseIn: CGRect(x: c.x - d, y: c.y - d, width: d * 2, height: d * 2)), with: .color(Ink.sign)) }
                if on || w > 1500 || atlas.state[s.id] == .ridden || s.width > 0.05 { let y = (p.map(\.y).max() ?? 0) + 11 * k, t = g.resolve(Text(r.name).font(.label(12 * min(k, 1.35), .semibold)).foregroundStyle(Ink.chalk)), sz = t.measure(in: .init(width: 300, height: 40)), c = CGPoint(x: at(.init(x: s.x, y: 0)).x, y: y + 4); g.fill(Path(CGRect(x: c.x - sz.width / 2 - 5, y: c.y - sz.height / 2 - 2, width: sz.width + 10, height: sz.height + 4)), with: .color(Ink.slate.opacity(0.72))); g.draw(t, at: c) } } }
    } }
    private func blob(_ m: GraphicsContext, _ p: [CGPoint], _ r: Double) { var q = Path(); for c in p { q.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }; m.fill(q, with: .color(.white)) }
}
