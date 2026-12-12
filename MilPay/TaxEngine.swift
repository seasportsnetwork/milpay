import Foundation

// MARK: - State tables

struct StateTax: Identifiable {
    enum Treatment { case noIncomeTax, exempt, exemptIfStationedOutside, taxed }

    let code: String
    let name: String
    let treatment: Treatment
    let note: String
    let single: [(Double, Double)]    // (lower threshold, rate)
    let married: [(Double, Double)]
    let standard: (Double, Double)                 // single, joint
    let exemption: (Double, Double, Double)        // single, joint, per dependent
    let credit: (Double, Double, Double)           // single, joint, per dependent (tax credits)

    var id: String { code }

    static func find(_ code: String) -> StateTax? { all.first { $0.code == code } }

    var summary: String {
        switch treatment {
        case .noIncomeTax: return "No income tax"
        case .exempt: return "Military pay exempt"
        case .exemptIfStationedOutside: return "Exempt if stationed outside"
        case .taxed: return "Military pay taxed"
        }
    }

    /// State of a 5-digit ZIP from its 3-digit prefix (USPS ranges).
    static func stateForZIP(_ zip: String) -> String? {
        guard zip.count >= 3, let p = Int(zip.prefix(3)) else { return nil }
        let ranges: [(ClosedRange<Int>, String)] = [
            (5...5, "NY"), (10...27, "MA"), (28...29, "RI"), (30...38, "NH"), (39...49, "ME"), (50...59, "VT"),
            (60...69, "CT"), (70...89, "NJ"), (100...149, "NY"), (150...196, "PA"), (197...199, "DE"),
            (200...200, "DC"), (201...201, "VA"), (202...205, "DC"), (206...219, "MD"), (220...246, "VA"),
            (247...268, "WV"), (270...289, "NC"), (290...299, "SC"), (300...319, "GA"), (320...349, "FL"),
            (350...369, "AL"), (370...385, "TN"), (386...397, "MS"), (398...399, "GA"), (400...427, "KY"),
            (430...459, "OH"), (460...479, "IN"), (480...499, "MI"), (500...528, "IA"), (530...549, "WI"),
            (550...567, "MN"), (569...569, "DC"), (570...577, "SD"), (580...588, "ND"), (590...599, "MT"),
            (600...629, "IL"), (630...658, "MO"), (660...679, "KS"), (680...693, "NE"), (700...714, "LA"),
            (716...729, "AR"), (730...749, "OK"), (750...799, "TX"), (800...816, "CO"), (820...831, "WY"),
            (832...838, "ID"), (840...847, "UT"), (850...865, "AZ"), (870...884, "NM"), (885...885, "TX"),
            (889...898, "NV"), (900...961, "CA"), (967...968, "HI"), (970...979, "OR"), (980...994, "WA"),
            (995...999, "AK"),
        ]
        return ranges.first { $0.0.contains(p) }?.1
    }
}

// MARK: - Federal withholding (IRS Pub. 15-T percentage method, annualized)

enum FederalWithholding {
    struct Params {
        let standard: [FilingStatus: Double]
        let brackets: [FilingStatus: [Double]]   // lower thresholds for 10,12,22,24,32,35,37%
        let allowance: Double                    // 2019-and-earlier W-4 allowance value
    }

    static let rates: [Double] = [0.10, 0.12, 0.22, 0.24, 0.32, 0.35, 0.37]

    static func params(year: Int) -> Params {
        switch year {
        case ..<2026:
            // 2025 Pub. 15-T was built on the pre-OBBB standard deduction.
            return Params(standard: [.single: 15_000, .married: 30_000, .headOfHousehold: 22_500],
                          brackets: [.single: [0, 11_925, 48_475, 103_350, 197_300, 250_525, 626_350],
                                     .married: [0, 23_850, 96_950, 206_700, 394_600, 501_050, 751_600],
                                     .headOfHousehold: [0, 17_000, 64_850, 103_350, 197_300, 250_500, 626_350]],
                          allowance: 4_300)
        case 2026:
            return Params(standard: [.single: 16_100, .married: 32_200, .headOfHousehold: 24_150],
                          brackets: [.single: [0, 12_400, 50_400, 105_700, 201_775, 256_225, 640_600],
                                     .married: [0, 24_800, 100_800, 211_400, 403_550, 512_450, 768_700],
                                     .headOfHousehold: [0, 17_700, 67_450, 105_700, 201_750, 256_200, 640_600]],
                          allowance: 4_300)
        default:
            return Params(standard: [.single: 16_600, .married: 33_200, .headOfHousehold: 24_925],
                          brackets: [.single: [0, 12_800, 52_025, 109_125, 208_325, 264_550, 661_375],
                                     .married: [0, 25_600, 104_050, 218_250, 416_650, 529_100, 793_650],
                                     .headOfHousehold: [0, 18_250, 69_650, 109_100, 208_300, 264_550, 661_350]],
                          allowance: 4_300)
        }
    }

    /// Tax on `income` using lower thresholds (scaled by `scale`, e.g. 0.5 for the Step 2 schedule).
    static func bracketTax(_ income: Double, lowers: [Double], scale: Double = 1) -> (tax: Double, marginal: Double) {
        guard income > 0 else { return (0, 0) }
        var tax = 0.0, marginal = rates[0]
        for i in lowers.indices {
            let lo = lowers[i] * scale
            let hi = i + 1 < lowers.count ? lowers[i + 1] * scale : .infinity
            guard income > lo else { break }
            tax += (min(income, hi) - lo) * rates[i]
            marginal = rates[i]
        }
        return (tax, marginal)
    }

    /// Annual federal income tax withholding and marginal rate for annual taxable wages.
    static func annual(wages: Double, profile p: Profile, year: Int) -> (withholding: Double, marginal: Double) {
        if p.w4Exempt { return (0, 0) }
        let prm = params(year: year)
        var result: (tax: Double, marginal: Double)

        if p.w4Legacy {
            // Form W-4 (2019 or earlier): allowances, STANDARD schedules (married → joint, single → single).
            let status: FilingStatus = p.legacyMarried ? .married : .single
            let adj: Double = status == .married ? 12_900 : 8_600
            let offset = (prm.standard[status] ?? 0) - adj
            let adjusted = wages - Double(p.legacyAllowances) * prm.allowance - offset
            result = bracketTax(adjusted, lowers: prm.brackets[status] ?? [])
        } else {
            let status = p.filingStatus
            let base = wages + p.w4OtherIncome - p.w4Deductions
            let std = prm.standard[status] ?? 0
            if p.w4Step2 {
                result = bracketTax(base - std / 2, lowers: prm.brackets[status] ?? [], scale: 0.5)
            } else {
                result = bracketTax(base - std, lowers: prm.brackets[status] ?? [])
            }
            let credits = Double(p.w4Children) * 2_200 + Double(p.w4OtherDependents) * 500
            result.tax = max(0, result.tax - credits)
        }
        return (result.tax + p.w4ExtraMonthly * 12, result.marginal)
    }
}

// MARK: - State liability (annual estimate)

enum StateIncomeTax {
    struct Result { let annual: Double; let marginal: Double; let explanation: String }

    static func annual(stateWages: Double, basicAnnual: Double, federalTax: Double, profile p: Profile) -> Result {
        guard let st = StateTax.find(p.stateCode) else { return Result(annual: 0, marginal: 0, explanation: "Choose your state of legal residence.") }
        let stationedIn = p.isStationedInHomeState
        var base = stateWages

        switch st.treatment {
        case .noIncomeTax:
            return Result(annual: 0, marginal: 0, explanation: st.note)
        case .exempt:
            return Result(annual: 0, marginal: 0, explanation: st.note)
        case .exemptIfStationedOutside:
            if st.code == "LA" {
                if !stationedIn { base = max(0, base - 50_000) }
            } else if !stationedIn {
                return Result(annual: 0, marginal: 0, explanation: "Not stationed in \(st.name): military pay is exempt.")
            }
            if st.code == "OR" { base = max(0, base - 6_000) }
        case .taxed:
            break
        }

        let joint = p.filingStatus == .married || (p.w4Legacy && p.legacyMarried)
        let deps = Double(p.w4Children + p.w4OtherDependents)
        var std = joint ? st.standard.1 : st.standard.0
        var exemptions = (joint ? st.exemption.1 : st.exemption.0) + deps * st.exemption.2
        var credits = (joint ? st.credit.1 : st.credit.0) + deps * st.credit.2

        switch st.code {
        case "VA":
            base -= max(0, min(15_000, 30_000 - basicAnnual))
        case "AL":
            base -= federalTax                      // Alabama deducts federal income tax
        case "PA":
            break
        case "CT":
            let start = joint ? 48_000.0 : 30_000.0
            exemptions = max(0, exemptions - max(0, (base - start)).rounded(.up))
        case "WI":
            let (start, rate) = joint ? (28_720.0, 0.19778) : (19_920.0, 0.12)
            std = max(0, std - max(0, base - start) * rate)
        case "UT":
            let start = joint ? 36_426.0 : 18_213.0
            credits = max(0, credits - max(0, base - start) * 0.013)
        case "OR":
            let limit = joint ? 250_000.0 : 125_000.0
            if base < limit { base -= min(federalTax, 8_500) }
            if base > (joint ? 200_000.0 : 100_000.0) { credits = 0 }
        default:
            break
        }

        let taxable = max(0, base - std - exemptions)
        let brackets = joint ? st.married : st.single
        var tax = 0.0, marginal = 0.0
        for (i, b) in brackets.enumerated() {
            let hi = i + 1 < brackets.count ? brackets[i + 1].0 : .infinity
            guard taxable > b.0 else { break }
            tax += (min(taxable, hi) - b.0) * b.1
            marginal = b.1
        }
        tax = max(0, tax - credits)
        return Result(annual: tax, marginal: marginal, explanation: st.note)
    }
}
