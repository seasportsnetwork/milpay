import Foundation
import Observation

struct PayBreakdown {
    var year: Int
    var yos: Int
    var basic: Double
    var bas: Double
    var bah: Double
    var specialTaxable: Double
    var specialTaxFree: Double

    var federal: Double
    var socialSecurity: Double
    var medicare: Double
    var state: Double
    var tspTraditional: Double
    var tspRoth: Double
    var sgli: Double
    var other: Double

    var marginalRate: Double
    var stateRate: Double
    var local: Double = 0

    var taxable: Double { basic + specialTaxable }
    var taxFree: Double { bas + bah + specialTaxFree }
    var gross: Double { taxable + taxFree }
    var taxes: Double { federal + socialSecurity + medicare + state }
    var deductions: Double { taxes + tspTraditional + tspRoth + sgli + other }
    var net: Double { gross - deductions }
    var perPaycheck: Double { net / 2 }

    /// Rough civilian salary needed to match this package, grossing up the tax-free allowances.
    var civilianEquivalentAnnual: Double {
        let lost = min(0.9, marginalRate + stateRate + 0.0765)
        return (taxable + taxFree / (1 - lost)) * 12
    }
}

enum PayCalculator {
    static func compute(profile p: Profile, year: PayYear, yos: Int) -> PayBreakdown? {
        guard let fullBasic = year.basicPay(p.grade, yos: yos, e1UnderFour: p.e1UnderFourMonths) else { return nil }
        // Guard/Reserve: each drill period pays 1/30 of monthly basic pay; no BAS/BAH while drilling.
        let basic = p.status.isDrilling ? fullBasic / 30 * Double(p.drillsPerMonth) : fullBasic
        let drilling = p.status.isDrilling

        let bas = (p.receivesBAS && !drilling) ? year.bas(for: p.grade) : 0
        let specialTaxable = p.specialPays.filter(\.taxable).reduce(0) { $0 + $1.amount }
        let specialTaxFree = p.specialPays.filter { !$0.taxable }.reduce(0) { $0 + $1.amount }

        // TSP (percent of basic pay), held to the annual elective deferral limit.
        var trad = basic * p.tspTraditionalPct / 100
        var roth = basic * p.tspRothPct / 100
        let annualTSP = (trad + roth) * 12
        if annualTSP > year.tax.tspElectiveLimit, annualTSP > 0 {
            let scale = year.tax.tspElectiveLimit / annualTSP
            trad *= scale; roth *= scale
        }

        let taxableMonthly = basic + specialTaxable
        var fedMonthly = 0.0, ss = 0.0, medicare = 0.0, state = 0.0, local = 0.0, marginal = 0.0, stateRate = 0.0
        if p.includeTaxes {
            let wages = (taxableMonthly - trad) * 12
            let fed = FederalWithholding.annual(wages: wages, profile: p, year: year.year)
            fedMonthly = fed.withholding / 12
            marginal = fed.marginal
            ss = min(taxableMonthly * 12, year.tax.socialSecurityWageBase) * 0.062 / 12
            let grossAnnual = taxableMonthly * 12
            medicare = (grossAnnual * 0.0145 + max(0, grossAnnual - 200_000) * 0.009) / 12
            // Pennsylvania doesn't exclude TSP/401(k) deferrals from state wages.
            let stateWages = p.stateCode == "PA" ? grossAnnual : wages
            let st = StateIncomeTax.annual(stateWages: stateWages, basicAnnual: basic * 12,
                                           federalTax: fed.withholding, profile: p)
            state = st.annual / 12
            stateRate = st.marginal
            local = wages * p.localTaxPct / 100 / 12
        }
        let other = p.otherDeductions.reduce(0) { $0 + $1.amount }

        return PayBreakdown(
            year: year.year, yos: yos,
            basic: basic, bas: bas, bah: drilling ? 0 : p.bah(year: year.year),
            specialTaxable: specialTaxable, specialTaxFree: specialTaxFree,
            federal: fedMonthly, socialSecurity: ss, medicare: medicare, state: state + local,
            tspTraditional: trad, tspRoth: roth, sgli: p.sgliMonthly, other: other,
            marginalRate: marginal, stateRate: stateRate, local: local)
    }
}

@Observable
final class AppStore {
    private static let key = "milpay.profile.v1"

    var profile: Profile

    init() {
        if UserDefaults.standard.bool(forKey: "demoProfile") {
            var p = Profile()
            p.grade = .o4; p.yearsOfService = 15; p.zip = "22079"; p.hasDependents = true
            p.tspTraditionalPct = 5; p.tspRothPct = 5; p.tspBalance = 85_000; p.stateCode = "VA"; p.w4Children = 2
            profile = p
            return
        }
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Profile.self, from: data) {
            profile = saved
        } else {
            profile = Profile()
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    @ObservationIgnored private var yearsCache: (key: String, value: [PayYear])?

    /// Pay years (cached — rebuilding the 2027 projection on every view update was wasted work).
    var years: [PayYear] {
        let key = "\(profile.projectedJuniorRaisePct)|\(profile.projectedSeniorRaisePct)"
        if let c = yearsCache, c.key == key { return c.value }
        let v = PayYears.all(junior: profile.projectedJuniorRaisePct, senior: profile.projectedSeniorRaisePct)
        yearsCache = (key, v)
        return v
    }

    func year(_ y: Int) -> PayYear {
        years.first { $0.year == y } ?? PayYears.y2026
    }

    /// YOS to use for a given pay year: today's YOS for the current/future year,
    /// or YOS as of 31 Dec for past years (when using PEBD).
    func yos(for year: Int) -> Int {
        let currentYear = Calendar.current.component(.year, from: .now)
        if year >= currentYear { return profile.yos(on: .now) }
        let endOfYear = Calendar.current.date(from: DateComponents(year: year, month: 12, day: 31)) ?? .now
        return profile.yos(on: endOfYear)
    }

    func breakdown(_ year: Int, holdYOS: Bool = true) -> PayBreakdown? {
        let yos = holdYOS ? profile.yos(on: .now) : yos(for: year)
        return PayCalculator.compute(profile: profile, year: self.year(year), yos: yos)
    }
}
