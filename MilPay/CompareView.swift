import SwiftUI
import Charts

/// Side-by-side "what if" comparisons: another year, a promotion, or a PCS move.
struct CompareView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case years = "Years", promotion = "Promotion", move = "PCS Move"
        var id: String { rawValue }
        var icon: String {
            switch self { case .years: return "calendar"; case .promotion: return "chevron.up.2"; case .move: return "shippingbox.fill" }
        }
    }

    @Environment(AppStore.self) private var store
    @State private var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: "uiTestCompare") ?? "") ?? .years
    @State private var promoGrade: Grade? = nil
    @State private var promoYOS: Int? = nil
    @State private var moveZIP = UserDefaults.standard.string(forKey: "uiTestMoveZIP") ?? ""
    @State private var moveDependents: Bool? = nil
    @State private var showMoveZIP = false
    @State private var overseas = false
    @State private var overseasPlace = ""
    @State private var oha: Double = 0
    @State private var cola: Double = 0

    static let overseasInstallations: [(region: String, places: [String])] = [
        ("Germany", ["Ramstein AB / Kaiserslautern", "Spangdahlem AB", "USAG Wiesbaden", "USAG Stuttgart", "USAG Bavaria (Grafenwöhr/Vilseck)", "USAG Ansbach"]),
        ("United Kingdom", ["RAF Lakenheath / Mildenhall", "RAF Alconbury / Croughton"]),
        ("Italy", ["Aviano AB", "NSA Naples", "NAS Sigonella", "USAG Vicenza"]),
        ("Spain & Portugal", ["NAVSTA Rota", "Lajes Field (Azores)"]),
        ("Belgium / Netherlands / Turkey", ["Chièvres / SHAPE", "JFC Brunssum", "Incirlik AB"]),
        ("Japan", ["Kadena AB (Okinawa)", "Camp Foster / Okinawa USMC", "Yokota AB", "Misawa AB", "Yokosuka", "Sasebo", "MCAS Iwakuni", "Camp Zama"]),
        ("Korea", ["Osan AB", "Kunsan AB", "Camp Humphreys"]),
        ("Pacific", ["Andersen AFB (Guam)", "Naval Base Guam"]),
        ("Middle East & Africa", ["NSA Bahrain", "Al Udeid AB (Qatar)", "Camp Arifjan (Kuwait)", "Camp Lemonnier (Djibouti)"]),
        ("Other", ["Pituffik SB (Greenland)", "Other overseas location"]),
    ]

    // MARK: Scenarios

    private struct Scenario {
        let title: String
        let subtitle: String
        let breakdown: PayBreakdown?
    }

    private func scenarios() -> [Scenario] {
        let p = store.profile
        let yos = p.yos()
        switch mode {
        case .years:
            let ya = store.year(p.compareFromYear), yb = store.year(p.compareToYear)
            return [Scenario(title: ya.shortLabel, subtitle: "\(p.grade.rawValue) · \(yos) yrs",
                             breakdown: PayCalculator.compute(profile: p, year: ya, yos: yos)),
                    Scenario(title: yb.shortLabel, subtitle: "\(p.grade.rawValue) · \(yos) yrs",
                             breakdown: PayCalculator.compute(profile: p, year: yb, yos: yos))]
        case .promotion:
            let y = store.year(p.payYear)
            var q = p
            q.grade = promoGrade ?? p.grade.nextUp ?? p.grade
            q.usePEBD = false
            q.yearsOfService = promoYOS ?? yos
            return [Scenario(title: "Now", subtitle: "\(p.grade.rawValue) · \(yos) yrs",
                             breakdown: PayCalculator.compute(profile: p, year: y, yos: yos)),
                    Scenario(title: "Promoted", subtitle: "\(q.grade.rawValue) · \(q.yearsOfService) yrs",
                             breakdown: PayCalculator.compute(profile: q, year: y, yos: q.yearsOfService))]
        case .move:
            let y = store.year(p.payYear)
            var q = p
            q.hasDependents = moveDependents ?? p.hasDependents
            let here = areaName(p.zip) ?? "Current station"
            if overseas {
                // OCONUS: BAH stops; OHA (rent + utilities) and overseas COLA are tax-free.
                q.zip = ""
                q.bahAuto = false
                q.bahMonthly = oha
                q.stationedInStateOverride = false
                if cola > 0 { q.specialPays.append(LineItem(name: "Overseas COLA", amount: cola, taxable: false)) }
                let there = overseasPlace.isEmpty ? "Pick a location" : overseasPlace
                return [Scenario(title: "Here", subtitle: here, breakdown: PayCalculator.compute(profile: p, year: y, yos: yos)),
                        Scenario(title: "Overseas", subtitle: there,
                                 breakdown: overseasPlace.isEmpty ? nil : PayCalculator.compute(profile: q, year: y, yos: yos))]
            }
            q.zip = moveZIP
            q.bahAuto = true
            q.stationedInStateOverride = nil
            let there = moveZIP.count == 5 ? (areaName(moveZIP) ?? moveZIP) : "Pick a ZIP"
            return [Scenario(title: "Here", subtitle: here, breakdown: PayCalculator.compute(profile: p, year: y, yos: yos)),
                    Scenario(title: "New station", subtitle: there,
                             breakdown: moveZIP.count == 5 ? PayCalculator.compute(profile: q, year: y, yos: yos) : nil)]
        }
    }

    private func areaName(_ zip: String) -> String? {
        guard let db = BAHDatabase.shared, let m = db.mhaIndex(forZIP: zip) else { return nil }
        return db.name(m)
    }

    // MARK: Body

    var body: some View {
        let s = scenarios()
        let a = s[0], b = s[1]

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    modePicker
                    hero(a, b)
                    controls
                    if let x = a.breakdown, let y = b.breakdown {
                        table(x, y, a.title, b.title)
                        chart(x, y, a.title, b.title)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
                .animation(.snappy, value: moveZIP)
            }
            .navigationTitle("Compare")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showMoveZIP) { ZIPSheet(zip: $moveZIP, title: "New duty station") }
        }
    }

    private var modePicker: some View {
        HStack(spacing: 8) {
            ForEach(Mode.allCases) { m in
                let on = m == mode
                Button {
                    mode = m
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: m.icon).font(.headline)
                        Text(m.rawValue).font(.caption.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .background(on ? Color.brandLight : Color.secondary.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Hero

    private func hero(_ a: Scenario, _ b: Scenario) -> some View {
        HeroCard {
            HStack(alignment: .top, spacing: 10) {
                side(a, highlight: false)
                Image(systemName: "arrow.right").font(.headline).opacity(0.7).padding(.top, 18)
                side(b, highlight: true)
                    .onTapGesture { if mode == .move && !overseas { showMoveZIP = true } }
            }
            if let x = a.breakdown, let y = b.breakdown {
                Divider().overlay(.white.opacity(0.3))
                Text("Change in total monthly pay").font(.subheadline).opacity(0.8)
                BigDelta(value: y.gross - x.gross)
                HStack(spacing: 8) {
                    HeroStat(title: "Per year", value: ((y.gross - x.gross) * 12).signedUSD0,
                             tint: deltaTint(y.gross - x.gross))
                    HeroStat(title: store.profile.includeTaxes ? "Take-home / mo" : "Pre-tax / mo",
                             value: (y.net - x.net).signedUSD0, tint: deltaTint(y.net - x.net))
                    HeroStat(title: "Change", value: x.gross > 0 ? ((y.gross - x.gross) / x.gross).signedPct : "—",
                             tint: deltaTint(y.gross - x.gross))
                }
            } else {
                Text(mode == .move ? (overseas ? "Choose an overseas station below and enter its OHA and COLA." : "Tap \"New station\" to search a city, base or ZIP.") : "One of these isn't on the pay table at those years of service.")
                    .font(.subheadline).opacity(0.85)
            }
        }
    }

    private func deltaTint(_ v: Double) -> Color {
        v > 0.004 ? Color.positive : (v < -0.004 ? Color.negative : .white)
    }

    private func side(_ s: Scenario, highlight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(s.title.uppercased()).font(.caption2.weight(.bold)).opacity(0.75)
            Text(s.breakdown?.gross.usd0 ?? "—")
                .font(.title2.weight(.bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(s.subtitle).font(.caption).opacity(0.8).lineLimit(2)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(highlight ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Controls

    private var controls: some View {
        @Bindable var store = store
        let p = store.profile
        let g = promoGrade ?? p.grade.nextUp ?? p.grade
        let y = promoYOS ?? p.yos()
        let deps = moveDependents ?? p.hasDependents

        return VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Compare against")
            switch mode {
            case .years:
                HStack(spacing: 8) {
                    yearMenu("From", $store.profile.compareFromYear)
                    yearMenu("To", $store.profile.compareToYear)
                    Spacer(minLength: 0)
                }
                Text("Same grade, years of service and ZIP — shows the raise and BAH change between years.")
                    .font(.caption).foregroundStyle(.secondary)
            case .promotion:
                HStack(spacing: 8) {
                    Menu {
                        ForEach(GradeCategory.allCases) { cat in
                            Section(cat.rawValue) {
                                ForEach(Grade.allCases.filter { $0.category == cat }) { gr in
                                    Button("\(gr.rawValue) · \(p.branch.title(gr))") { promoGrade = gr }
                                }
                            }
                        }
                    } label: { ChipLabel(icon: "star.fill", caption: "New grade", value: g.rawValue, accent: true) }
                    StepperTile(label: "Years of service", value: "\(y)",
                                minus: { promoYOS = max(0, y - 1) },
                                plus: { promoYOS = min(40, y + 1) })
                }
                Text("Uses \(store.year(p.payYear).shortLabel) pay tables with your ZIP and dependents, so BAH moves to the new grade's rate.")
                    .font(.caption).foregroundStyle(.secondary)
            case .move:
                Picker("Where", selection: $overseas) {
                    Text("Stateside").tag(false)
                    Text("Overseas (OCONUS)").tag(true)
                }
                .pickerStyle(.segmented)
                if overseas {
                    overseasControls(deps: deps)
                } else {
                    HStack(spacing: 8) {
                        Button { showMoveZIP = true } label: {
                            ChipLabel(icon: "mappin.and.ellipse", caption: "New station",
                                      value: moveZIP.isEmpty ? "Search city, base or ZIP" : (areaName(moveZIP) ?? moveZIP), accent: true)
                        }
                        .buttonStyle(.plain)
                        if !moveZIP.isEmpty {
                            Button { moveZIP = "" } label: {
                                Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear new station")
                        }
                        Spacer(minLength: 0)
                    }
                    dependentsChip(deps)
                    Text("Compares BAH and state-tax treatment at the new duty station using \(store.year(p.payYear).shortLabel) rates.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func dependentsChip(_ deps: Bool) -> some View {
        Button { moveDependents = !deps } label: {
            ChipLabel(icon: deps ? "person.2.fill" : "person.fill", caption: "Dependents", value: deps ? "With" : "None")
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func overseasControls(deps: Bool) -> some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(Self.overseasInstallations, id: \.region) { group in
                    Section(group.region) {
                        ForEach(group.places, id: \.self) { place in
                            Button(place) { overseasPlace = place }
                        }
                    }
                }
            } label: {
                ChipLabel(icon: "globe.europe.africa.fill", caption: "Overseas station",
                          value: overseasPlace.isEmpty ? "Choose location" : overseasPlace, accent: true)
            }
            if !overseasPlace.isEmpty {
                Button { overseasPlace = ""; oha = 0; cola = 0 } label: {
                    Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear overseas station")
            }
            Spacer(minLength: 0)
        }
        dependentsChip(deps)
        Card {
            LabeledContent("OHA (rent + utilities) / mo") {
                TextField("OHA", value: $oha, format: .currency(code: "USD"))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 120)
            }
            LabeledContent("Overseas COLA / mo") {
                TextField("COLA", value: $cola, format: .currency(code: "USD"))
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 120)
            }
            HStack(spacing: 12) {
                Link(destination: URL(string: "https://www.travel.dod.mil/Allowances/Overseas-Housing-Allowance/")!) {
                    Label("OHA calculator", systemImage: "safari")
                }
                Link(destination: URL(string: "https://www.travel.dod.mil/Allowances/Overseas-Cost-of-Living-Allowance/")!) {
                    Label("COLA calculator", systemImage: "safari")
                }
            }
            .font(.subheadline.weight(.semibold))
            Text("Overseas you get OHA instead of BAH, plus a COLA that depends on the location, grade, years and family size. DoD only publishes these through its online calculators, so look yours up and enter them here. Both are tax-free, and states that exempt pay while stationed outside the state stop taxing you.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        Text("Add Hardship Duty Pay, Family Separation Allowance or other location pays on the Calculator's Overview tab if they apply.")
            .font(.caption).foregroundStyle(.secondary)
    }

    private func yearMenu(_ caption: String, _ binding: Binding<Int>) -> some View {
        Menu {
            Picker(caption, selection: binding) {
                ForEach(store.years) { Text($0.label).tag($0.year) }
            }
        } label: {
            ChipLabel(icon: "calendar", caption: caption, value: store.year(binding.wrappedValue).shortLabel, accent: caption == "To")
        }
    }

    // MARK: Table

    private struct Row { let label: String; let a: Double; let b: Double; let bold: Bool }

    private func table(_ x: PayBreakdown, _ y: PayBreakdown, _ ta: String, _ tb: String) -> some View {
        var rows: [Row] = [
            Row(label: "Basic pay", a: x.basic, b: y.basic, bold: false),
            Row(label: overseas && mode == .move ? "Housing (BAH/OHA)" : "Housing (BAH)", a: x.bah, b: y.bah, bold: false),
            Row(label: "Food (BAS)", a: x.bas, b: y.bas, bold: false),
        ]
        if x.specialTaxable + x.specialTaxFree + y.specialTaxable + y.specialTaxFree > 0 {
            rows.append(Row(label: "Special pay", a: x.specialTaxable + x.specialTaxFree, b: y.specialTaxable + y.specialTaxFree, bold: false))
        }
        rows.append(Row(label: "Total pay", a: x.gross, b: y.gross, bold: true))
        if store.profile.includeTaxes { rows.append(Row(label: "Taxes", a: -x.taxes, b: -y.taxes, bold: false)) }
        rows.append(Row(label: store.profile.includeTaxes ? "Take-home" : "Before taxes", a: x.net, b: y.net, bold: true))

        return Card {
            HStack {
                Text(" ").frame(maxWidth: .infinity, alignment: .leading)
                Text(ta).font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 74, alignment: .trailing)
                Text(tb).font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 74, alignment: .trailing)
                Text("Change").font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 70, alignment: .trailing)
            }
            ForEach(rows.indices, id: \.self) { i in
                let r = rows[i]
                let d = r.b - r.a
                if r.bold { Divider() }
                HStack {
                    Text(r.label).font(r.bold ? .subheadline.weight(.semibold) : .subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
                    Text(r.a.usd0).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 74, alignment: .trailing)
                    Text(r.b.usd0).font(.subheadline.weight(.semibold)).monospacedDigit()
                        .frame(width: 74, alignment: .trailing)
                    Text(abs(d) < 0.5 ? "—" : d.signedUSD0)
                        .font(.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(abs(d) < 0.5 ? Color.secondary : (d > 0 ? Color.positive : Color.negative))
                        .frame(width: 70, alignment: .trailing)
                }
            }
        }
    }

    // MARK: Chart

    private struct Bar: Identifiable { let id = UUID(); let part: String; let who: String; let value: Double }

    private func chart(_ x: PayBreakdown, _ y: PayBreakdown, _ ta: String, _ tbIn: String) -> some View {
        let tb = tbIn == ta ? tbIn + " (B)" : tbIn   // keep legend keys unique
        let net = store.profile.includeTaxes ? "Take-home" : "Net"
        let bars: [Bar] = [
            Bar(part: "Basic", who: ta, value: x.basic), Bar(part: "Basic", who: tb, value: y.basic),
            Bar(part: "BAH", who: ta, value: x.bah), Bar(part: "BAH", who: tb, value: y.bah),
            Bar(part: "BAS", who: ta, value: x.bas), Bar(part: "BAS", who: tb, value: y.bas),
            Bar(part: net, who: ta, value: x.net), Bar(part: net, who: tb, value: y.net),
        ]
        return Card(title: "Side by side") {
            Chart(bars) { bar in
                BarMark(x: .value("Part", bar.part), y: .value("Amount", bar.value))
                    .foregroundStyle(by: .value("Scenario", bar.who))
                    .position(by: .value("Scenario", bar.who))
                    .cornerRadius(5)
            }
            .chartForegroundStyleScale([ta: Color.brandLight.opacity(0.4), tb: Color.brandLight])
            .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(d.compactUSD) } } } }
            .chartLegend(position: .top, alignment: .leading)
            .frame(height: 210)
        }
    }
}
