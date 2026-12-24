public enum DistanceComparison: Hashable {
    case walk(Walk)
    case benchmark(Benchmark)

    // Approximate walking distances in metres along the named routes.
    public enum Walk: Double, CaseIterable {
        // https://gygl.beijing.gov.cn/mlgy/mlgy_gyjg01/201912/t20191211_1048145.html
        case seventeenArchBridge = 150
        // https://gygl.beijing.gov.cn/whgy/whgy_wsgc/201912/t20191206_885689.html
        case longCorridor = 728
        // https://www.hzzx.gov.cn/cshz/content/2015-11/05/content_5971031.htm
        case baiCauseway = 1_000

        // Cumulative distances from Waibaidu Bridge along the same Shanghai walk.
        // https://www.hichinaguide.com/zh/shanghai/hongkou-waibaidu-luxun-walk/
        case lesterInstitute = 1_600
        case oldMillfun = 2_800
        case shenYinmoHouse = 3_800
        case luXunHouse = 5_000
        case luXunPark = 5_800

        // https://www.sydney.com/things-to-do/nature-and-parks/walks/bondi-to-coogee-coastal-walk
        case bondiToCoogee = 6_000
        // https://cgj.sz.gov.cn/xsmh/gysz/szld/content/post_10701026.html
        case shenzhenBayWest = 6_600
        // https://www.hiking.gov.hk/trail/info/id/MkpYc3Jud1ZjS2RFbzE1Qkhza0htdz09
        case peakToPokFuLam = 7_000
        // https://www.northernbeaches.nsw.gov.au/things-to-do/recreation-area/manly-scenic-walkway
        case manlyToSpitBridge = 10_000
        // https://www.hiking.gov.hk/trail/info/id/N2ptQ3BGSUdScnRGTzllNXZ6Uk8vUT09
        case tinFuTsaiToTuenMun = 15_600
        // https://cgj.sz.gov.cn/xsmh/gysz/szld/content/post_10701026.html
        case shenzhenBay = 19_600
        // https://www.news.gov.hk/chi/2025/11/20251113/20251113_120742_395.html
        case hongKongTrail = 50_000
        // https://www.gohk.gov.hk/tc/spots/spot_detail.php?spot=MacLehose+Trail+%28Tai+Po+sections%29
        case macLehoseTrail = 100_000
        // https://www.westhighlandway.org/the-route/
        case westHighlandWay = 154_000
        // https://www.japan.travel/en/ph/special-features/nakasendo-trail/
        case nakasendo = 534_000
    }

    public enum Benchmark: Double, CaseIterable {
        case pool = 50
        case track = 400
        case fiveK = 5_000
        case halfMarathon = 21_097.5
        case marathon = 42_195
        case hundredK = 100_000
        case equator = 40_075_000

        fileprivate static func suggested(for metres: Double) -> Self {
            if let milestone = allCases.first(where: { (0.9...1.02).contains(metres / $0.rawValue) }) {
                return milestone
            }
            switch metres {
            case ..<100: return .pool
            case ..<2_000: return .track
            case ..<Self.fiveK.rawValue: return .fiveK
            case ..<Self.marathon.rawValue: return .marathon
            case ..<Self.hundredK.rawValue: return .hundredK
            case ..<(Self.equator.rawValue / 100): return .marathon
            default: return .equator
            }
        }
    }

    public static func options(for metres: Double) -> [Self] {
        // Routes are shortest first, so a tie goes to the walk already completed.
        let walks = Walk.allCases
            .filter { abs(metres - $0.rawValue) <= $0.rawValue * 0.05 }
            .sorted { abs(metres - $0.rawValue) < abs(metres - $1.rawValue) }

        // Preserve the existing cycle, starting at the most relevant benchmark.
        let limit = max(Benchmark.track.rawValue, metres * 1_000)
        let benchmarks = Benchmark.allCases.filter { $0.rawValue <= limit }
        let first = benchmarks.firstIndex(of: .suggested(for: metres)) ?? 0
        let ordered = benchmarks[first...] + benchmarks[..<first]
        return walks.map(Self.walk) + ordered.map(Self.benchmark)
    }

    public static func nextIndex(for metres: Double, after last: Self?) -> Int {
        // The nearest routes can change order between visits.
        guard let last else { return 0 }
        let choices = options(for: metres)
        guard let index = choices.firstIndex(of: last) else { return 0 }
        return (index + 1) % choices.count
    }
}
