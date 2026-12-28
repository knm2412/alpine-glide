import simd
import SkiInput

/// The shape of a slope and the peaks around it.
struct Terrain {
    var mood = 1, slope = 0.38, curve = 1.0, bump = 1.0, mogul = 0.0, ramp = 0.0, patches = false, lanes = false
    var shape = TrailShape.open
    var trees: Float = 0.78
    var peak = F4(1, 0, 0, 0)       // height, seed, landmark peak size, 0 sharp pyramid or 1 volcano
    static let school = Terrain(slope: 0.27)          // plain snow, for lessons and the menu
    static let freeSki = Terrain(mogul: 1.25, ramp: 1.4, patches: true)
    /// Endless, wide and nearly straight, with smooth snow between the jumps and the rails.
    static let training = Terrain(mood: 0, slope: 0.40, bump: 0.35, ramp: 1.3, lanes: true, shape: TrailShape(amp1: 5, len1: 130, amp2: 0, len2: 40, width: 17, length: 1e7, phase: 0), trees: 0.6, peak: F4(1.2, 17, 0, 0))
    static let hills = Terrain(mood: 0, slope: 0.54, curve: 0.45, bump: 0.5, mogul: 1.5, trees: 0.5, peak: F4(0.8, 9, 0, 0))
}

/// Trail ratings as they appear on North American trail signs.
enum Grade: String, CaseIterable { case easy = "Green Circle", medium = "Blue Square", hard = "Black Diamond", extreme = "Double Black Diamond" }

/// Real ski mountains and runs. How each trail winds is the game's own take, not surveyed terrain.
struct Mountain {
    /// Shown small and grey under the name.
    var country: String { place.components(separatedBy: ", ").last! }
    var name: String, place: String, grade: Grade, terrain: Terrain
    var length: Int { Int(terrain.shape.length) }

    private static func m(_ n: String, _ p: String, _ g: Grade, _ mood: Int, _ slope: Double, _ curve: Double, _ bump: Double, _ trees: Float, _ height: Float, land: Float = 0, volcano: Bool = false) -> Mountain {
        let seed = Float(n.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 997 }) / 10
        // Harder trails wind more tightly, are narrower, and go on for longer.
        let k = Double(seed) / 99.7, w = 0.8 + 0.2 * curve, size = 0.9 + 0.25 * k, base = g == .easy ? (18.0, 78.0, 5.0, 42.0, 7.5, 1200.0) : g == .medium ? (24.0, 75.0, 6.5, 40.0, 6.3, 1700.0) : g == .hard ? (27.0, 72.0, 8.0, 38.0, 5.3, 2200.0) : (29.0, 71.0, 9.0, 37.0, 4.8, 2500.0)
        let shape = TrailShape(amp1: base.0 * w * size, len1: base.1 * size, amp2: base.2 * w, len2: base.3, width: base.4, length: base.5 + (k * 50).rounded() * 10, phase: k * 6.28)
        return Mountain(name: n, place: p, grade: g, terrain: Terrain(mood: mood, slope: slope * 1.45, curve: curve, bump: bump, mogul: g == .easy ? 0 : g == .medium ? 1.0 : g == .hard ? 1.25 : 1.45, ramp: g == .easy ? 1.0 : g == .medium ? 1.3 : g == .hard ? 1.6 : 1.75, patches: true, shape: shape, trees: trees, peak: F4(height, seed, land, volcano ? 1 : 0)))
    }
    /// A real run or slope area on each mountain.
    /// Times to beat: one run each by a decent but imperfect computer skier. Run the app with --targets to make them again after changing the trails or the skiing.
    private static let targets: [String: Double] = [
        "Buttermilk": 130.2, "Alpe di Siusi": 113.6, "Levi": 104.3, "Geilo": 135.2,
        "Okemo": 125.8, "Sunshine Village": 125.5, "Cardrona": 107.0, "Yongpyong": 130.9,
        "La Plagne": 95.1, "Hakuba": 116.9, "Bansko": 124.6, "Perisher": 128.4,
        "Zermatt": 178.3, "Niseko": 179.6, "Vail": 171.5, "Park City": 159.1,
        "Lake Louise": 144.6, "Cortina d'Ampezzo": 164.8, "Åre": 168.5, "Valle Nevado": 153.6,
        "Val Thorens": 151.5, "Gudauri": 148.4, "Garmisch": 184.5, "Banff Norquay": 150.1,
        "Chamonix": 205.5, "Kitzbühel": 204.8, "Whistler Blackcomb": 187.3, "St. Anton": 191.1,
        "Big Sky": 183.0, "Whiteface": 193.9, "Val d'Isère": 180.9, "Wengen": 199.2,
        "Sun Valley": 185.2, "Kvitfjell": 207.0, "Bormio": 206.9, "Beaver Creek": 203.3,
        "Jackson Hole": 224.7, "Verbier": 216.0, "Palisades Tahoe": 204.1, "Alyeska": 229.2,
        "Portillo": 196.9, "Mayrhofen": 223.9, "Snowbird": 201.0, "Crested Butte": 230.1,
        "Taos": 195.1, "Stowe": 241.6, "Mad River Glen": 213.5, "Courchevel": 197.3,
    ]
    var target: Double { Self.targets[name] ?? 0 }
    static let all: [Mountain] = [
        m("Buttermilk", "Colorado, USA", .easy, 1, 0.19, 0.6, 0.6, 0.75, 0.95),
        m("Alpe di Siusi", "Dolomites, Italy", .easy, 4, 0.17, 0.4, 0.9, 0.25, 1.10),
        m("Levi", "Lapland, Finland", .easy, 2, 0.18, 0.5, 0.6, 0.85, 0.35),
        m("Geilo", "Norway", .easy, 5, 0.18, 0.6, 0.9, 0.35, 0.45),
        m("Okemo", "Vermont, USA", .easy, 0, 0.20, 0.9, 0.7, 1.00, 0.40),
        m("Sunshine Village", "Banff, Canada", .easy, 1, 0.21, 0.7, 1.0, 0.45, 1.15),
        m("Cardrona", "New Zealand", .easy, 5, 0.21, 0.6, 1.3, 0.00, 0.80),
        m("Yongpyong", "South Korea", .easy, 7, 0.19, 0.8, 0.6, 0.90, 0.45),
        m("La Plagne", "France", .easy, 0, 0.20, 0.7, 1.0, 0.40, 1.10),
        m("Hakuba", "Nagano, Japan", .easy, 5, 0.22, 0.9, 0.9, 0.80, 1.15),
        m("Bansko", "Bulgaria", .easy, 6, 0.21, 0.9, 0.7, 0.95, 0.95),
        m("Perisher", "Australia", .easy, 1, 0.18, 0.7, 1.0, 0.50, 0.30),

        m("Zermatt", "Switzerland", .medium, 0, 0.26, 0.9, 1.0, 0.20, 0.55, land: 1.0),
        m("Niseko", "Hokkaido, Japan", .medium, 5, 0.25, 0.9, 1.3, 0.65, 0.25, land: 0.9, volcano: true),
        m("Vail", "Colorado, USA", .medium, 1, 0.26, 1.0, 1.0, 0.75, 0.85),
        m("Park City", "Utah, USA", .medium, 0, 0.27, 1.1, 0.9, 0.80, 0.80),
        m("Lake Louise", "Alberta, Canada", .medium, 5, 0.27, 1.0, 1.0, 0.85, 1.25),
        m("Cortina d'Ampezzo", "Dolomites, Italy", .medium, 4, 0.28, 1.1, 0.9, 0.55, 1.25),
        m("Åre", "Sweden", .medium, 2, 0.26, 1.0, 1.0, 0.60, 0.55),
        m("Valle Nevado", "Andes, Chile", .medium, 6, 0.28, 0.9, 1.4, 0.00, 1.30),
        m("Val Thorens", "France", .medium, 1, 0.28, 0.9, 1.2, 0.00, 1.20),
        m("Gudauri", "Caucasus, Georgia", .medium, 7, 0.27, 0.8, 1.5, 0.00, 1.25),
        m("Garmisch", "Bavaria, Germany", .medium, 5, 0.28, 1.2, 0.8, 0.95, 1.05),
        m("Banff Norquay", "Alberta, Canada", .medium, 8, 0.29, 1.1, 0.9, 0.95, 1.20),

        m("Chamonix", "Mont Blanc, France", .hard, 5, 0.37, 1.3, 1.6, 0.15, 1.50),
        m("Kitzbühel", "Tyrol, Austria", .hard, 0, 0.38, 1.7, 1.2, 0.80, 0.95),
        m("Whistler Blackcomb", "British Columbia, Canada", .hard, 3, 0.34, 1.4, 1.4, 0.85, 1.15),
        m("St. Anton", "Arlberg, Austria", .hard, 6, 0.35, 1.4, 1.7, 0.35, 1.20),
        m("Big Sky", "Montana, USA", .hard, 8, 0.36, 1.3, 1.4, 0.55, 0.65, land: 0.95),
        m("Whiteface", "New York, USA", .hard, 3, 0.34, 1.6, 1.1, 1.00, 0.50),
        m("Val d'Isère", "France", .hard, 1, 0.36, 1.4, 1.3, 0.30, 1.35),
        m("Wengen", "Bernese Oberland, Switzerland", .hard, 5, 0.35, 1.5, 1.2, 0.55, 1.45),
        m("Sun Valley", "Idaho, USA", .hard, 0, 0.35, 1.3, 1.2, 0.60, 0.80),
        m("Kvitfjell", "Norway", .hard, 2, 0.36, 1.4, 1.0, 0.90, 0.40),
        m("Bormio", "Lombardy, Italy", .hard, 4, 0.38, 1.5, 1.2, 0.70, 1.15),
        m("Beaver Creek", "Colorado, USA", .hard, 1, 0.37, 1.3, 1.1, 0.90, 0.85),

        m("Jackson Hole", "Wyoming, USA", .extreme, 1, 0.41, 1.3, 1.5, 0.65, 1.30),
        m("Verbier", "Switzerland", .extreme, 4, 0.41, 1.4, 1.5, 0.20, 1.35),
        m("Palisades Tahoe", "California, USA", .extreme, 1, 0.40, 1.3, 1.6, 0.60, 0.90),
        m("Alyeska", "Alaska, USA", .extreme, 2, 0.41, 1.4, 1.5, 0.60, 1.20),
        m("Portillo", "Andes, Chile", .extreme, 7, 0.43, 1.2, 1.6, 0.00, 1.45),
        m("Mayrhofen", "Zillertal, Austria", .extreme, 0, 0.45, 1.2, 1.1, 0.50, 1.15),
        m("Snowbird", "Utah, USA", .extreme, 1, 0.42, 1.4, 1.5, 0.45, 1.30),
        m("Crested Butte", "Colorado, USA", .extreme, 0, 0.43, 1.3, 1.6, 0.55, 0.60, land: 0.9),
        m("Taos", "New Mexico, USA", .extreme, 6, 0.41, 1.4, 1.5, 0.70, 1.10),
        m("Stowe", "Vermont, USA", .extreme, 3, 0.40, 1.6, 1.4, 1.00, 0.45),
        m("Mad River Glen", "Vermont, USA", .extreme, 5, 0.40, 1.7, 1.7, 1.00, 0.40),
        m("Courchevel", "France", .extreme, 7, 0.42, 1.3, 1.5, 0.10, 1.40),
    ]
}
