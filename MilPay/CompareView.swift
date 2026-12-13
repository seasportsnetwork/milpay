import SwiftUI
import QuartzCore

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
    /// Which comparisons this screen offers (Compare tab: years + promotion; Planner: PCS move).
    let modes: [Mode]
    /// Embedded inside another scrolling screen (no own navigation/scroll).
    var embedded = false
    @State private var mode: Mode
    @State private var dataReady = false

    init(modes: [Mode] = [.years, .promotion], embedded: Bool = false) {
        self.modes = modes
        self.embedded = embedded
        let requested = Mode(rawValue: UserDefaults.standard.string(forKey: "uiTestCompare") ?? "")
        _mode = State(initialValue: requested.flatMap { modes.contains($0) ? $0 : nil } ?? modes.first ?? .years)
    }
    @State private var promoGrade: Grade? = nil
    @State private var promoYOS: Int? = nil
    @State private var moveZIP = UserDefaults.standard.string(forKey: "uiTestMoveZIP") ?? ""
    @State private var moveDependents: Bool? = nil
    @State private var showMoveZIP = false
    @State private var overseas = false
    @State private var overseasLoc: OverseasCOLA.Location? = nil
    @State private var showOverseas = false
    @State private var ohaOverride: Double? = nil
    @State private var editing: String? = nil      // "COLA" or "OHA"
    @State private var editText = ""
    @State private var colaOverride: Double? = nil

    private var colaDependents: Int {
        let p = store.profile
        let deps = moveDependents ?? p.hasDependents
        guard deps else { return 0 }
        return max(1, p.w4Children + p.w4OtherDependents + (p.filingStatus == .married ? 1 : 0))
    }

    /// Estimated monthly overseas COLA for the chosen location at your grade and years.
    private var colaEstimate: Double {
        guard let loc = overseasLoc else { return 0 }
        let p = store.profile
        let basic = store.year(p.payYear).basicPay(p.grade, yos: p.yos()) ?? 0
        return OverseasCOLA.shared.monthlyCOLA(index: loc.index, annualPay: basic * 12, dependents: colaDependents)
    }

    private var cola: Double { colaOverride ?? colaEstimate }

    private var ohaEstimate: (rent: Double, util: Double)? {
        guard let loc = overseasLoc else { return nil }
        let p = store.profile
        return OverseasOHA.shared.monthly(code: loc.code, grade: p.grade, dependents: moveDependents ?? p.hasDependents)
    }

    private var oha: Double { ohaOverride ?? ohaEstimate.map { $0.rent + $0.util } ?? 0 }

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
                let there = overseasLoc?.title ?? "Pick a location"
                return [Scenario(title: "Here", subtitle: here, breakdown: PayCalculator.compute(profile: p, year: y, yos: yos)),
                        Scenario(title: "Overseas", subtitle: there,
                                 breakdown: overseasLoc == nil ? nil : PayCalculator.compute(profile: q, year: y, yos: yos))]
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
        if embedded {
            content
        } else {
            NavigationStack {
                ScrollView {
                    content
                        .padding(.horizontal)
                        .padding(.bottom, 24)
                }
                .navigationTitle("Compare")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        VStack(spacing: 16) {
            if modes.count > 1 { modePicker }
            if mode == .move && !dataReady {
                VStack(spacing: 12) {
                    ProgressView().controlSize(.large)
                    Text("Loading housing and overseas rates…").font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 220)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .transition(.opacity)
            } else {
                let s = scenarios()
                let a = s[0], b = s[1]
                hero(a, b)
                controls
                if let x = a.breakdown, let y = b.breakdown {
                    table(x, y, a.title, b.title)
                    chart(x, y, a.title, b.title)
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: dataReady)
        .task {
            // Load the big lookup tables off the main thread, then show the screen.
            await Task.detached(priority: .userInitiated) {
                _ = BAHDatabase.shared
                _ = PlacesIndex.shared
                _ = OverseasCOLA.shared
                _ = OverseasOHA.shared
            }.value
            dataReady = true
            if UserDefaults.standard.bool(forKey: "perfCompare") { await runPerf() }
        }
        .alert(editing == "OHA" ? "OHA per month" : "Overseas COLA per month",
               isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("Amount", text: $editText).keyboardType(.decimalPad)
            Button("Save") {
                let v = Double(editText.filter { "0123456789.".contains($0) }) ?? 0
                if editing == "OHA" { ohaOverride = v } else { colaOverride = v }
                editing = nil
            }
            Button("Cancel", role: .cancel) { editing = nil }
        }
        .sheet(isPresented: $showOverseas) { OverseasPicker(selection: Binding(get: { overseasLoc }, set: { overseasLoc = $0; colaOverride = nil; ohaOverride = nil })) }
        .sheet(isPresented: $showMoveZIP) { ZIPSheet(zip: $moveZIP, title: "New duty station") }
    }

    /// Test-only: drives the screen and prints how long each change keeps the main thread busy.
    @MainActor private func runPerf() async {
        try? await Task.sleep(for: .seconds(3))
        let first = OverseasCOLA.shared.locations.first { $0.code == "DE700" }
        let steps: [(String, () -> Void)] = [
            ("mode-years", { mode = .years }), ("mode-promotion", { mode = .promotion }), ("mode-move", { mode = .move }),
            ("zip-set", { moveZIP = "92136" }), ("zip-clear", { moveZIP = "" }),
            ("overseas-on", { overseas = true }), ("overseas-pick", { overseasLoc = first }),
            ("overseas-off", { overseas = false }), ("mode-years-2", { mode = .years }),
        ]
        let usable = steps.filter { st in modes.count > 1 || !st.0.hasPrefix("mode") }
        for round in 0..<2 {
            for (name, act) in usable {
                let t0 = CACurrentMediaTime()
                act()
                await withCheckedContinuation { c in DispatchQueue.main.async { c.resume() } }
                let ms = Int((CACurrentMediaTime() - t0) * 1000)
                print("PERF r\(round) \(name) \(ms)ms"); fflush(stdout)
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
        print("PERF done"); fflush(stdout)
    }

    private var modePicker: some View {
        HStack(spacing: 8) {
            ForEach(modes) { m in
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
                .buttonStyle(PressableStyle())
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
                Text(mode == .move ? (overseas ? "Choose an overseas station below — COLA fills in automatically; add your OHA." : "Tap \"New station\" to search a city, base or ZIP.") : "One of these isn't on the pay table at those years of service.")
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
                HStack(spacing: 6) {
                    ForEach([false, true], id: \.self) { o in
                        Button { overseas = o } label: {
                            Text(o ? "Overseas (OCONUS)" : "Stateside")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                                .foregroundStyle(overseas == o ? Color.white : Color.primary)
                                .background(overseas == o ? Color.brandLight : Color.secondary.opacity(0.12), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                if overseas {
                    overseasControls(deps: deps)
                } else {
                    HStack(spacing: 8) {
                        Button { showMoveZIP = true } label: {
                            ChipLabel(icon: "mappin.and.ellipse", caption: "New station",
                                      value: moveZIP.isEmpty ? "Search city, base or ZIP" : (areaName(moveZIP) ?? moveZIP), accent: true)
                        }
                        .buttonStyle(PressableStyle())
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

    private func editableAmount(_ key: String, _ value: Double) -> some View {
        Button {
            editText = String(format: "%.2f", value)
            editing = key
        } label: {
            HStack(spacing: 4) {
                Text(value.usd).font(.headline).monospacedDigit()
                Image(systemName: "pencil").font(.caption).foregroundStyle(Color.brandLight)
            }
        }
        .buttonStyle(PressableStyle())
    }

    private func dependentsChip(_ deps: Bool) -> some View {
        Button { moveDependents = !deps } label: {
            ChipLabel(icon: deps ? "person.2.fill" : "person.fill", caption: "Dependents", value: deps ? "With" : "None")
        }
        .buttonStyle(PressableStyle())
    }

    @ViewBuilder
    private func overseasControls(deps: Bool) -> some View {
        HStack(spacing: 8) {
            Button { showOverseas = true } label: {
                ChipLabel(icon: "globe.europe.africa.fill", caption: "Overseas station",
                          value: overseasLoc?.title ?? "Choose location", accent: true)
            }
            .buttonStyle(PressableStyle())
            if overseasLoc != nil {
                Button { overseasLoc = nil; ohaOverride = nil; colaOverride = nil } label: {
                    Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear overseas station")
            }
            Spacer(minLength: 0)
        }
        dependentsChip(deps)
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Overseas COLA / mo")
                    if let loc = overseasLoc {
                        Text(colaOverride == nil ? "Auto · index \(Int(loc.index)) · \(colaDependents) dependents" : "Entered by you")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                editableAmount("COLA", cola)
            }
            if colaOverride != nil {
                Button("Use automatic estimate") { colaOverride = nil }.font(.caption.weight(.semibold))
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("OHA (rent + utilities) / mo")
                    if ohaOverride != nil {
                        Text("Entered by you").font(.caption2).foregroundStyle(.secondary)
                    } else if let e = ohaEstimate {
                        Text("Auto · rent ceiling \(e.rent.usd0) + utilities \(e.util.usd0)").font(.caption2).foregroundStyle(.secondary)
                    } else if overseasLoc != nil {
                        Text("No built-in rate here — enter yours").font(.caption2).foregroundStyle(.orange)
                    }
                }
                Spacer()
                editableAmount("OHA", oha)
            }
            if ohaOverride != nil && ohaEstimate != nil {
                Button("Use automatic estimate") { ohaOverride = nil }.font(.caption.weight(.semibold))
            }
            Link(destination: URL(string: "https://www.travel.dod.mil/Allowances/Overseas-Housing-Allowance/")!) {
                Label("Check on the DTMO OHA calculator", systemImage: "safari")
            }
            .font(.subheadline.weight(.semibold))
            Text("Estimates. COLA uses DoD's overseas COLA index for the location and the spendable-income table. OHA assumes rent at the ceiling plus the utility allowance, from approximate 2025 ceilings for 28 major installations — OHA moves with exchange rates and you're paid actual rent up to the ceiling. Both are tax-free. Tap a number to override it.")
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

    private func chart(_ x: PayBreakdown, _ y: PayBreakdown, _ ta: String, _ tb: String) -> some View {
        let net = store.profile.includeTaxes ? "Take-home" : "Net pay"
        let rows: [(String, Double, Double)] = [("Basic pay", x.basic, y.basic), ("Housing", x.bah, y.bah),
                                                ("Food (BAS)", x.bas, y.bas), (net, x.net, y.net)]
        let top = max(rows.map { max($0.1, $0.2) }.max() ?? 1, 1)
        return Card(title: "Side by side") {
            HStack(spacing: 14) {
                legendDot(Color.brandLight.opacity(0.4), ta)
                legendDot(Color.brandLight, tb)
            }
            .font(.caption)
            ForEach(rows.indices, id: \.self) { i in
                let r = rows[i]
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.0).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    bar(r.1, top: top, color: Color.brandLight.opacity(0.4))
                    bar(r.2, top: top, color: Color.brandLight)
                }
            }
        }
    }

    private func legendDot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 5) { Circle().fill(c).frame(width: 8, height: 8); Text(t) }
    }

    private func bar(_ v: Double, top: Double, color: Color) -> some View {
        GeometryReader { geo in
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(color)
                    .frame(width: max(2, (geo.size.width - 70) * v / top))
                Text(v.usd0).font(.caption2.weight(.semibold)).monospacedDigit()
            }
        }
        .frame(height: 14)
    }
}
