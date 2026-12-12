import Foundation

extension Grade {
    /// Ordering by seniority (prior-enlisted O grades sit just above their regular counterparts).
    var level: Double {
        switch self {
        case .e1: return 1; case .e2: return 2; case .e3: return 3; case .e4: return 4; case .e5: return 5
        case .e6: return 6; case .e7: return 7; case .e8: return 8; case .e9: return 9
        case .w1: return 11; case .w2: return 12; case .w3: return 13; case .w4: return 14; case .w5: return 15
        case .o1: return 20; case .o1e: return 20.5; case .o2: return 21; case .o2e: return 21.5
        case .o3: return 22; case .o3e: return 22.5; case .o4: return 23; case .o5: return 24
        case .o6: return 25; case .o7: return 26; case .o8: return 27; case .o9: return 28; case .o10: return 29
        }
    }
}

struct CareerYear: Identifiable {
    var id: Int { yos }
    let yos: Int
    let calendarYear: Int
    let age: Int
    let grade: Grade
    let monthlyBasic: Double
    let annualBasic: Double
    let annualBAS: Double
    let annualBAH: Double
    var annualTotal: Double { annualBasic + annualBAS + annualBAH }
    let memberTSP: Double
    let govTSP: Double
    var cumulative: Double = 0
    var tspMemberOnly: Double = 0   // end-of-year balance without agency contributions
    var tspWithGov: Double = 0      // end-of-year balance with BRS agency contributions
}

struct PensionOption: Identifiable {
    let system: RetirementSystem
    let multiplier: Double
    let monthly: Double
    let lifetime: Double
    let tspAtRetirement: Double
    var id: String { system.rawValue }
    var annual: Double { monthly * 12 }
    var total: Double { lifetime + tspAtRetirement }
}

struct RetirementResult {
    let eligible: Bool
    let yos: Int
    let retireAge: Int
    let yearsInRetirement: Int
    let high3: Double
    let finalGrade: Grade
    let legacy: PensionOption
    let brs: PensionOption
}

enum Planner {
    static let baseYear = PayYears.y2026

    static func typicalPromotions(from grade: Grade, yos: Int) -> [Promotion] {
        let path: [(Grade, Int)]
        switch grade.category {
        case .enlisted: path = [(.e2, 1), (.e3, 2), (.e4, 3), (.e5, 5), (.e6, 10), (.e7, 14), (.e8, 18), (.e9, 21)]
        case .warrant: path = [(.w2, 10), (.w3, 16), (.w4, 22), (.w5, 26)]
        case .officer: path = [(.o2, 2), (.o3, 4), (.o4, 10), (.o5, 16), (.o6, 22)]
        case .priorEnlisted: path = [(.o2e, max(yos + 1, 6)), (.o3e, max(yos + 2, 8)), (.o4, max(yos + 4, 14)), (.o5, max(yos + 10, 20)), (.o6, max(yos + 16, 26))]
        }
        return path
            .filter { $0.0.level > grade.level && $0.1 > yos }
            .map { Promotion(grade: $0.0, atYOS: $0.1) }
    }

    static func effectivePromotions(_ p: Profile) -> [Promotion] {
        let list = p.promotions.isEmpty ? typicalPromotions(from: p.grade, yos: p.yos()) : p.promotions
        return list.sorted { $0.atYOS < $1.atYOS }
    }

    /// Agency (government) TSP contribution rate under BRS for a member contribution rate.
    static func brsAgencyRate(memberPct: Double, yos: Int) -> Double {
        let auto = 0.01
        guard yos < 26 else { return auto }
        let m = memberPct / 100
        let match = min(m, 0.03) + 0.5 * min(max(m - 0.03, 0), 0.02)
        return auto + match
    }

    static func career(_ p: Profile) -> [CareerYear] {
        let startYOS = p.yos()
        let endYOS = max(p.careerLengthYOS, startYOS + 1)
        let r = p.annualRaisePct / 100
        let ret = p.tspReturnPct / 100
        let promos = effectivePromotions(p)
        let thisYear = Calendar.current.component(.year, from: .now)
        let memberPct = p.tspTraditionalPct + p.tspRothPct

        var rows: [CareerYear] = []
        var cumulative = 0.0
        var balMember = p.tspBalance, balGov = p.tspBalance
        var grade = p.grade

        for yos in startYOS..<endYOS {
            if let promo = promos.last(where: { $0.atYOS <= yos }), promo.grade.level > grade.level { grade = promo.grade }
            let ahead = Double(yos - startYOS)
            let f = pow(1 + r, ahead)
            let basicNow = baseYear.basicPay(grade, yos: yos)
                ?? baseYear.basicPay(grade, yos: baseYear.minimumYOS(for: grade)) ?? 0
            let monthly = basicNow * f
            let annualBasic = monthly * 12
            let bas = (p.receivesBAS ? baseYear.bas(for: grade) : 0) * 12 * f
            let bah = p.bah(year: baseYear.year, grade: grade) * 12 * f

            let member = min(annualBasic * memberPct / 100, baseYear.tax.tspElectiveLimit * f)
            let gov = annualBasic * brsAgencyRate(memberPct: memberPct, yos: yos)

            balMember = balMember * (1 + ret) + member * (1 + ret / 2)
            balGov = balGov * (1 + ret) + (member + gov) * (1 + ret / 2)

            var row = CareerYear(
                yos: yos, calendarYear: thisYear + Int(ahead), age: p.entryAge + yos, grade: grade,
                monthlyBasic: monthly, annualBasic: annualBasic, annualBAS: bas, annualBAH: bah,
                memberTSP: member, govTSP: gov)
            cumulative += row.annualTotal
            row.cumulative = cumulative
            row.tspMemberOnly = balMember
            row.tspWithGov = balGov
            rows.append(row)
        }
        return rows
    }

    static func retirement(_ p: Profile, career rows: [CareerYear]) -> RetirementResult {
        let yos = p.careerLengthYOS
        let eligible = yos >= 20
        let last3 = rows.suffix(3)
        let high3 = last3.isEmpty ? 0 : last3.reduce(0) { $0 + $1.monthlyBasic } / Double(last3.count)
        let retireAge = p.entryAge + yos
        let years = max(0, p.lifeExpectancy - retireAge)
        let cola = p.colaPct / 100

        func option(_ sys: RetirementSystem) -> PensionOption {
            let mult = (sys == .brs ? 0.020 : 0.025) * Double(yos)
            let monthly = eligible ? high3 * mult : 0
            var lifetime = 0.0
            for k in 0..<years { lifetime += monthly * 12 * pow(1 + cola, Double(k)) }
            let tsp = sys == .brs ? (rows.last?.tspWithGov ?? p.tspBalance) : (rows.last?.tspMemberOnly ?? p.tspBalance)
            return PensionOption(system: sys, multiplier: mult, monthly: monthly, lifetime: lifetime, tspAtRetirement: tsp)
        }

        return RetirementResult(eligible: eligible, yos: yos, retireAge: retireAge, yearsInRetirement: years,
                                high3: high3, finalGrade: rows.last?.grade ?? p.grade,
                                legacy: option(.high3), brs: option(.brs))
    }

    /// Grow a balance with no new contributions.
    static func grow(_ balance: Double, years: Int, rate: Double) -> Double {
        balance * pow(1 + rate / 100, Double(max(0, years)))
    }
}
