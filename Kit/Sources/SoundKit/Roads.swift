import RideCore

extension Route {
    /// What the tyres run on. The mountain and coast roads are new and smooth, farm and desert roads have been mended for years, and in the far north snow lies on them.
    public func surface(season: Season) -> Surface {
        if isReal { return id.hasPrefix("central-park") ? .smooth : id.hasPrefix("nine-w") ? .patched : .coarse }
        switch biome { case .winter: return .snow; case .desert, .farmland: return .patched; case .highland, .volcanic: return .coarse; case .park: return .smooth; case .alpine, .coast, .forest, .fjord, .autumn, .blossom: return .smooth }
    }
    /// Places with a sound of their own: running water, and bells.
    public static func murmurs(_ p: Place) -> Bool { p.kind == .landmark && ["creek", "spring", "loch", "ravine", "falls", "burn", "bethesda", "pool"].contains { p.id.contains($0) } }
    public static func rings(_ p: Place) -> Bool { p.kind == .chapel || p.kind == .landmark && ["church", "cassandra", "chapel"].contains { p.id.contains($0) } }
}
