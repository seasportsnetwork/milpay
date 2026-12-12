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
    case headOfHousehold = "Head of Household"
    var id: String { rawValue }
    var short: String {
        switch self { case .single: return "Single / MFS"; case .married: return "Married jointly"; case .headOfHousehold: return "Head of household" }
    }
}

enum RetirementSystem: String, Codable, CaseIterable, Identifiable {
    case brs = "Blended (BRS)"
    case high3 = "Legacy High-3"
    var id: String { rawValue }
}

enum DutyStatus: String, Codable, CaseIterable, Identifiable {
    case active = "Active Duty", guardsman = "National Guard", reserve = "Reserve"
    var id: String { rawValue }
    var isDrilling: Bool { self != .active }
}

enum Appearance: String, Codable, CaseIterable, Identifiable {
    case system = "System", dark = "Dark", light = "Light"
    var id: String { rawValue }
}

struct Promotion: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var grade: Grade
    var atYOS: Int
}

struct Profile: Codable, Equatable {
    var branch: Branch = .airForce
    var status: DutyStatus = .active
    var drillsPerMonth: Int = 4
    var grade: Grade = .o4
    var yearsOfService: Int = 12
    var usePEBD: Bool = false
    var pebd: Date = Calendar.current.date(byAdding: .year, value: -12, to: .now) ?? .now
    var e1UnderFourMonths: Bool = false

    // Housing
    var bahAuto: Bool = true
    var zip: String = ""
    var hasDependents: Bool = true
    var bahMonthly: Double = 0          // used when bahAuto == false
    var receivesBAS: Bool = true
    var specialPays: [LineItem] = []

    // Deductions / taxes
    var tspTraditionalPct: Double = 5
    var tspRothPct: Double = 0
    var sgliMonthly: Double = 26
    var filingStatus: FilingStatus = .married
    var stateTaxPct: Double = 0          // legacy, unused
    var includeTaxes: Bool = true
    // Form W-4
    var w4Legacy: Bool = false           // 2019-or-earlier W-4 (allowances)
    var w4Step2: Bool = false
    var w4Children: Int = 0              // qualifying children under 17 ($2,200 each)
    var w4OtherDependents: Int = 0       // other dependents ($500 each)
    var w4OtherIncome: Double = 0        // Step 4(a), annual
    var w4Deductions: Double = 0         // Step 4(b), annual
    var w4ExtraMonthly: Double = 0       // Step 4(c), per month
    var w4Exempt: Bool = false
    var legacyMarried: Bool = true
    var legacyAllowances: Int = 0
    // State
    var stateCode: String = ""           // state of legal residence (HOR/SLR)
    var stationedInStateOverride: Bool? = nil
    var localTaxPct: Double = 0
    var otherDeductions: [LineItem] = []

    // Projection
    var projectedJuniorRaisePct: Double = 6.0   // E-1…O-3, all warrant & O-E
    var projectedSeniorRaisePct: Double = 5.0   // O-4 and above

    // Planner
    var retirementSystem: RetirementSystem = .brs
    var promotions: [Promotion] = []
    var careerLengthYOS: Int = 20
    var annualRaisePct: Double = 3.5
    var entryAge: Int = 22
    var lifeExpectancy: Int = 85
    var colaPct: Double = 2.5
    var tspBalance: Double = 0
    var tspReturnPct: Double = 6.0

    // UI state
    var compareFromYear: Int = 2025
    var compareToYear: Int = 2026
    var payYear: Int = 2026
    var appearance: Appearance = .system

    init() {}

    /// Tolerant decoding so new fields never wipe a saved profile.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Profile()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        status = v(.status, d.status); drillsPerMonth = v(.drillsPerMonth, d.drillsPerMonth)
        branch = v(.branch, d.branch); grade = v(.grade, d.grade); yearsOfService = v(.yearsOfService, d.yearsOfService)
        usePEBD = v(.usePEBD, d.usePEBD); pebd = v(.pebd, d.pebd); e1UnderFourMonths = v(.e1UnderFourMonths, d.e1UnderFourMonths)
        bahAuto = v(.bahAuto, d.bahAuto); zip = v(.zip, d.zip); hasDependents = v(.hasDependents, d.hasDependents)
        bahMonthly = v(.bahMonthly, d.bahMonthly); receivesBAS = v(.receivesBAS, d.receivesBAS); specialPays = v(.specialPays, d.specialPays)
        tspTraditionalPct = v(.tspTraditionalPct, d.tspTraditionalPct); tspRothPct = v(.tspRothPct, d.tspRothPct)
        sgliMonthly = v(.sgliMonthly, d.sgliMonthly); filingStatus = v(.filingStatus, d.filingStatus)
        stateTaxPct = v(.stateTaxPct, d.stateTaxPct); includeTaxes = v(.includeTaxes, d.includeTaxes)
        w4Legacy = v(.w4Legacy, d.w4Legacy); w4Step2 = v(.w4Step2, d.w4Step2); w4Children = v(.w4Children, d.w4Children)
        w4OtherDependents = v(.w4OtherDependents, d.w4OtherDependents); w4OtherIncome = v(.w4OtherIncome, d.w4OtherIncome)
        w4Deductions = v(.w4Deductions, d.w4Deductions); w4ExtraMonthly = v(.w4ExtraMonthly, d.w4ExtraMonthly)
        w4Exempt = v(.w4Exempt, d.w4Exempt); legacyMarried = v(.legacyMarried, d.legacyMarried)
        legacyAllowances = v(.legacyAllowances, d.legacyAllowances); stateCode = v(.stateCode, d.stateCode)
        stationedInStateOverride = (try? c.decodeIfPresent(Bool.self, forKey: .stationedInStateOverride)) ?? nil
        localTaxPct = v(.localTaxPct, d.localTaxPct); otherDeductions = v(.otherDeductions, d.otherDeductions)
        projectedJuniorRaisePct = v(.projectedJuniorRaisePct, d.projectedJuniorRaisePct)
        projectedSeniorRaisePct = v(.projectedSeniorRaisePct, d.projectedSeniorRaisePct)
        retirementSystem = v(.retirementSystem, d.retirementSystem); promotions = v(.promotions, d.promotions)
        careerLengthYOS = v(.careerLengthYOS, d.careerLengthYOS); annualRaisePct = v(.annualRaisePct, d.annualRaisePct)
        entryAge = v(.entryAge, d.entryAge); lifeExpectancy = v(.lifeExpectancy, d.lifeExpectancy); colaPct = v(.colaPct, d.colaPct)
        tspBalance = v(.tspBalance, d.tspBalance); tspReturnPct = v(.tspReturnPct, d.tspReturnPct)
        compareFromYear = v(.compareFromYear, d.compareFromYear); compareToYear = v(.compareToYear, d.compareToYear)
        payYear = v(.payYear, d.payYear); appearance = v(.appearance, d.appearance)
    }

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

    /// Duty station state from the ZIP, if known.
    var dutyState: String? { StateTax.stateForZIP(zip) }

    /// Whether you're stationed in your state of legal residence (auto from ZIP unless overridden).
    var isStationedInHomeState: Bool {
        if let o = stationedInStateOverride { return o }
        guard let d = dutyState else { return false }
        return d == stateCode
    }

    var mhaIndex: Int? { BAHDatabase.shared?.mhaIndex(forZIP: zip) }

    /// BAH for a pay year (auto from ZIP, or the manual amount).
    func bah(year: Int, grade g: Grade? = nil) -> Double {
        guard bahAuto else { return bahMonthly }
        guard let db = BAHDatabase.shared, let m = mhaIndex else { return 0 }
        return db.rate(year: year, mha: m, grade: g ?? grade, dependents: hasDependents) ?? 0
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
                v.map { (($0 * (1 + pct)) * 100).rounded() / 100 }
            }
        }
        let e1 = ((y2026.e1UnderFourMonths * (1 + junior / 100)) * 100).rounded() / 100
        return PayYear(
            year: 2027, isProjected: true,
            effectiveNote: "Projection: \(junior.formatted())% for E/W/O-1–O-3, \(senior.formatted())% for O-4+. Caps, BAS and tax brackets held at 2026 values until published.",
            table: t, e1UnderFourMonths: e1,
            capGeneralOfficer: y2026.capGeneralOfficer, capOther: y2026.capOther,
            // Same convention as the Military.com calculator: 2026 pay × raise (to the cent), BAS in whole dollars.
            basEnlisted: y2026.basEnlisted.rounded(.down), basOfficer: y2026.basOfficer.rounded(.down), tax: tax2026)
    }

    static func all(junior: Double, senior: Double) -> [PayYear] {
        [y2025, y2026, projected2027(junior: junior, senior: senior)]
    }
}
