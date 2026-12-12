import Foundation

// MARK: - Grade

enum GradeCategory: String, CaseIterable, Identifiable {
    case enlisted = "Enlisted"
    case warrant = "Warrant"
    case officer = "Officer"
    case priorEnlisted = "Officer (Prior Enl.)"
    var id: String { rawValue }
}

enum Grade: String, CaseIterable, Codable, Identifiable, Hashable {
    case e1 = "E-1", e2 = "E-2", e3 = "E-3", e4 = "E-4", e5 = "E-5", e6 = "E-6", e7 = "E-7", e8 = "E-8", e9 = "E-9"
    case w1 = "W-1", w2 = "W-2", w3 = "W-3", w4 = "W-4", w5 = "W-5"
    case o1 = "O-1", o2 = "O-2", o3 = "O-3", o4 = "O-4", o5 = "O-5", o6 = "O-6", o7 = "O-7", o8 = "O-8", o9 = "O-9", o10 = "O-10"
    case o1e = "O-1E", o2e = "O-2E", o3e = "O-3E"

    var id: String { rawValue }

    var category: GradeCategory {
        switch self {
        case .e1, .e2, .e3, .e4, .e5, .e6, .e7, .e8, .e9: return .enlisted
        case .w1, .w2, .w3, .w4, .w5: return .warrant
        case .o1e, .o2e, .o3e: return .priorEnlisted
        default: return .officer
        }
    }

    var isEnlisted: Bool { category == .enlisted }
    var isGeneralOfficer: Bool { [.o7, .o8, .o9, .o10].contains(self) }

    /// O-3 and below (incl. warrant, enlisted, O-E) vs O-4 and above — used for tiered raises.
    var isSeniorOfficer: Bool { [.o4, .o5, .o6, .o7, .o8, .o9, .o10].contains(self) }

    /// Air Force / Space Force-style rank title.
    var title: String {
        switch self {
        case .e1: return "Airman Basic"
        case .e2: return "Airman"
        case .e3: return "Airman First Class"
        case .e4: return "Senior Airman"
        case .e5: return "Staff Sergeant"
        case .e6: return "Technical Sergeant"
        case .e7: return "Master Sergeant"
        case .e8: return "Senior Master Sergeant"
        case .e9: return "Chief Master Sergeant"
        case .w1: return "Warrant Officer 1"
        case .w2: return "Chief Warrant Officer 2"
        case .w3: return "Chief Warrant Officer 3"
        case .w4: return "Chief Warrant Officer 4"
        case .w5: return "Chief Warrant Officer 5"
        case .o1: return "Second Lieutenant"
        case .o2: return "First Lieutenant"
        case .o3: return "Captain"
        case .o4: return "Major"
        case .o5: return "Lieutenant Colonel"
        case .o6: return "Colonel"
        case .o7: return "Brigadier General"
        case .o8: return "Major General"
        case .o9: return "Lieutenant General"
        case .o10: return "General"
        case .o1e: return "2nd Lt (4+ yrs prior enlisted)"
        case .o2e: return "1st Lt (4+ yrs prior enlisted)"
        case .o3e: return "Captain (4+ yrs prior enlisted)"
        }
    }
}

// MARK: - Line items & profile

struct LineItem: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var name: String
    var amount: Double
    var taxable: Bool = true
}

enum FilingStatus: String, Codable, CaseIterable, Identifiable {
    case single = "Single"
    case married = "Married Filing Jointly"
    var id: String { rawValue }
}

struct Profile: Codable, Equatable {
    var grade: Grade = .o4
    var yearsOfService: Int = 12
    var usePEBD: Bool = false
    var pebd: Date = Calendar.current.date(byAdding: .year, value: -12, to: .now) ?? .now
    var e1UnderFourMonths: Bool = false

    var bahMonthly: Double = 0
    var receivesBAS: Bool = true
    var specialPays: [LineItem] = []

    var tspTraditionalPct: Double = 5
    var tspRothPct: Double = 0
    var sgliMonthly: Double = 26
    var filingStatus: FilingStatus = .married
    var stateTaxPct: Double = 0
    var otherDeductions: [LineItem] = []

    var projectedJuniorRaisePct: Double = 6.0   // E-1…O-3, all warrant & O-E
    var projectedSeniorRaisePct: Double = 5.0   // O-4 and above

    var compareFromYear: Int = 2025
    var compareToYear: Int = 2026
    var payYear: Int = 2026

    /// Cumulative years of service for pay on a given date.
    func yos(on date: Date = .now) -> Int {
        guard usePEBD else { return yearsOfService }
        let comps = Calendar.current.dateComponents([.year], from: pebd, to: date)
        return max(0, min(40, comps.year ?? 0))
    }

    /// The next longevity step after `date`, if PEBD is in use.
    func nextLongevityStep(after date: Date = .now) -> (yos: Int, date: Date)? {
        guard usePEBD else { return nil }
        let current = yos(on: date)
        guard let next = PayData.yosThresholds.first(where: { $0 > current }),
              let when = Calendar.current.date(byAdding: .year, value: next, to: pebd) else { return nil }
        return (next, when)
    }
}

// MARK: - Year data

struct TaxParams {
    var single: [(upTo: Double, rate: Double)]
    var married: [(upTo: Double, rate: Double)]
    var standardSingle: Double
    var standardMarried: Double
    var socialSecurityWageBase: Double
    var tspElectiveLimit: Double
}

struct PayYear: Identifiable {
    let year: Int
    let isProjected: Bool
    let effectiveNote: String
    let table: [String: [Double?]]
    let e1UnderFourMonths: Double
    let capGeneralOfficer: Double   // Executive Schedule Level II
    let capOther: Double            // Executive Schedule Level V
    let basEnlisted: Double
    let basOfficer: Double
    let tax: TaxParams

    var id: Int { year }
    var label: String { isProjected ? "\(year) (proj.)" : "\(year)" }
    var shortLabel: String { isProjected ? "\(year)*" : "\(year)" }

    static func columnIndex(forYOS yos: Int) -> Int {
        PayData.yosThresholds.lastIndex(where: { $0 <= yos }) ?? 0
    }

    /// Monthly basic pay actually paid (caps applied). Nil when the grade has no rate at that YOS.
    func basicPay(_ grade: Grade, yos: Int, e1UnderFour: Bool = false) -> Double? {
        if grade == .e1 && e1UnderFour { return e1UnderFourMonths }
        guard let row = table[grade.rawValue] else { return nil }
        guard let raw = row[Self.columnIndex(forYOS: yos)] else { return nil }
        return min(raw, grade.isGeneralOfficer ? capGeneralOfficer : capOther)
    }

    func bas(for grade: Grade) -> Double { grade.isEnlisted ? basEnlisted : basOfficer }

    /// First YOS at which the grade appears on the table.
    func minimumYOS(for grade: Grade) -> Int {
        guard let row = table[grade.rawValue], let i = row.firstIndex(where: { $0 != nil }) else { return 0 }
        return PayData.yosThresholds[i]
    }
}

enum PayYears {
    static let tax2025 = TaxParams(
        single: [(11_925, 0.10), (48_475, 0.12), (103_350, 0.22), (197_300, 0.24), (250_525, 0.32), (626_350, 0.35), (.infinity, 0.37)],
        married: [(23_850, 0.10), (96_950, 0.12), (206_700, 0.22), (394_600, 0.24), (501_050, 0.32), (751_600, 0.35), (.infinity, 0.37)],
        standardSingle: 15_750, standardMarried: 31_500,
        socialSecurityWageBase: 176_100, tspElectiveLimit: 23_500)

    static let tax2026 = TaxParams(
        single: [(12_400, 0.10), (50_400, 0.12), (105_700, 0.22), (201_775, 0.24), (256_225, 0.32), (640_600, 0.35), (.infinity, 0.37)],
        married: [(24_800, 0.10), (100_800, 0.12), (211_400, 0.22), (403_550, 0.24), (512_450, 0.32), (768_700, 0.35), (.infinity, 0.37)],
        standardSingle: 16_100, standardMarried: 32_200,
        socialSecurityWageBase: 184_500, tspElectiveLimit: 24_500)

    static let y2025 = PayYear(
        year: 2025, isProjected: false,
        effectiveNote: "Effective 1 Apr 2025 — 4.5% raise plus junior-enlisted pay table reform (E-1–E-4 got +10% more).",
        table: PayData.basicPay2025, e1UnderFourMonths: 2_144.10,
        capGeneralOfficer: 18_808.20, capOther: 15_258.30,
        basEnlisted: 465.77, basOfficer: 320.78, tax: tax2025)

    static let y2026 = PayYear(
        year: 2026, isProjected: false,
        effectiveNote: "Effective 1 Jan 2026 — 3.8% across-the-board raise.",
        table: PayData.basicPay2026, e1UnderFourMonths: 2_225.70,
        capGeneralOfficer: 18_999.90, capOther: 15_408.30,
        basEnlisted: 476.95, basOfficer: 328.48, tax: tax2026)

    /// 2027 isn't final yet: the FY27 NDAA authorizes up to 6% (E, W, O-1–O-3) / 5% (O-4+).
    static func projected2027(junior: Double, senior: Double) -> PayYear {
        var t: [String: [Double?]] = [:]
        for g in Grade.allCases {
            let pct = (g.isSeniorOfficer ? senior : junior) / 100
            t[g.rawValue] = (y2026.table[g.rawValue] ?? []).map { v in
                v.map { (($0 * (1 + pct)) * 10).rounded() / 10 }
            }
        }
        let e1 = ((y2026.e1UnderFourMonths * (1 + junior / 100)) * 10).rounded() / 10
        return PayYear(
            year: 2027, isProjected: true,
            effectiveNote: "Projection: \(junior.formatted())% for E/W/O-1–O-3, \(senior.formatted())% for O-4+. Caps, BAS and tax brackets held at 2026 values until published.",
            table: t, e1UnderFourMonths: e1,
            capGeneralOfficer: y2026.capGeneralOfficer, capOther: y2026.capOther,
            basEnlisted: y2026.basEnlisted, basOfficer: y2026.basOfficer, tax: tax2026)
    }

    static func all(junior: Double, senior: Double) -> [PayYear] {
        [y2025, y2026, projected2027(junior: junior, senior: senior)]
    }
}
