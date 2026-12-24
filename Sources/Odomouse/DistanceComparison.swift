import Foundation
import Odometer

extension DistanceComparison {
    var symbol: String {
        switch self {
        case .walk: "figure.walk"
        case .benchmark(let benchmark): benchmark.symbol
        }
    }

    func summary(for metres: Double) -> String {
        switch self {
        case .walk(let route):
            let (start, end) = route.endpoints
            if metres < route.rawValue {
                return remainingDistance(route.rawValue - metres, to: end)
            }
            return Localization.text("Walk from \(start) to \(end)")
        case .benchmark(let benchmark):
            return benchmark.summary(for: metres)
        }
    }
}

private extension DistanceComparison.Walk {
    var endpoints: (String, String) {
        switch self {
        case .seventeenArchBridge: (Localization.text("Kuoru Pavilion"), Localization.text("Nanhu Island"))
        case .longCorridor: (Localization.text("Yaoyue Gate"), Localization.text("Shizhang Pavilion"))
        case .baiCauseway: (Localization.text("Broken Bridge"), Localization.text("Autumn Moon"))
        case .lesterInstitute: (Localization.text("Waibaidu"), Localization.text("Lester Institute"))
        case .oldMillfun: (Localization.text("Waibaidu"), Localization.text("1933 Old Millfun"))
        case .shenYinmoHouse: (Localization.text("Waibaidu"), Localization.text("Shen Yinmo House"))
        case .luXunHouse: (Localization.text("Waibaidu"), Localization.text("Lu Xun House"))
        case .luXunPark: (Localization.text("Waibaidu"), Localization.text("Lu Xun Park"))
        case .bondiToCoogee: (Localization.text("Bondi"), Localization.text("Coogee"))
        case .shenzhenBayWest: (Localization.text("Zhongxin River"), Localization.text("Nanhai Hotel"))
        case .peakToPokFuLam: (Localization.text("The Peak"), Localization.text("Pok Fu Lam Reservoir Rd"))
        case .manlyToSpitBridge: (Localization.text("Manly"), Localization.text("Spit Bridge"))
        case .tinFuTsaiToTuenMun: (Localization.text("Tin Fu Tsai"), Localization.text("Tuen Mun"))
        case .shenzhenBay: (Localization.text("Mangroves"), Localization.text("Sea World"))
        case .hongKongTrail: (Localization.text("The Peak"), Localization.text("Big Wave Bay"))
        case .macLehoseTrail: (Localization.text("Pak Tam Chung"), Localization.text("Tuen Mun"))
        case .westHighlandWay: (Localization.text("Milngavie"), Localization.text("Fort William"))
        case .nakasendo: (Localization.text("Kyoto"), Localization.text("Tokyo"))
        }
    }
}

private func remainingDistance(_ remaining: Double, to destination: String) -> String {
    let value = remaining >= 1_000 ? remaining / 1_000 : max(remaining, 0.01)
    let digits = value < 1 ? 2 : value < 10 ? 1 : 0
    let distance = value.formatted(.number.precision(.fractionLength(0...digits)))
    let unit = Localization.text(remaining >= 1_000 ? "km" : "m")
    return Localization.text("\(distance) \(unit) left to finish \(destination)")
}

private extension DistanceComparison.Benchmark {
    var symbol: String {
        switch self {
        case .pool: "figure.pool.swim"
        case .track: "figure.run"
        case .equator: "globe"
        default: "flag.checkered"
        }
    }

    private var lengthName: String {
        switch self {
        case .pool: Localization.text("a 50 m pool")
        case .track: Localization.text("a 400 m lap")
        case .fiveK: Localization.text("a 5K")
        case .halfMarathon: Localization.text("a half marathon")
        case .marathon: Localization.text("a marathon")
        case .hundredK: Localization.text("a 100K")
        case .equator: Localization.text("the equator")
        }
    }

    func summary(for metres: Double) -> String {
        let ratio = metres / rawValue
        if ratio < 0.9 {
            if ratio > 0 && ratio < 0.001 {
                let minimum = 0.001.formatted(.percent)
                return Localization.text("Under \(minimum) of \(lengthName)")
            }
            let percent = ratio.formatted(.percent.precision(.fractionLength(0...1)))
            return Localization.text("\(percent) of \(lengthName)")
        }
        if ratio < 1 {
            return remainingDistance(rawValue - metres, to: lengthName)
        }
        let digits = ratio < 100 ? 2 : ratio < 1_000 ? 1 : 0
        let count = ratio.formatted(.number.precision(.fractionLength(0...digits)))
        switch self {
        case .pool: return Localization.text("50 m pool lengths: \(count)")
        case .track: return Localization.text("400 m track laps: \(count)")
        case .fiveK: return Localization.text("5K runs: \(count)")
        case .halfMarathon: return Localization.text("Half marathons: \(count)")
        case .marathon: return Localization.text("Marathons: \(count)")
        case .hundredK: return Localization.text("100K runs: \(count)")
        case .equator: return Localization.text("Trips around Earth: \(count)")
        }
    }
}
