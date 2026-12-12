import SwiftUI
import Charts

/// One-screen, live-updating pay calculator: inputs on top, results below.
struct CalculatorView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case overview = "Overview", basic = "Basic Pay", allowances = "Allowances", taxes = "Taxes"
        var id: String { rawValue }
    }

    @Environment(AppStore.self) private var store
    @State private var section: Pane = Pane(rawValue: UserDefaults.standard.string(forKey: "uiTestPane") ?? "") ?? .overview
    @State private var showSettings = false
    @State private var showZIP = false

    var body: some View {
        @Bindable var store = store
        let year = store.year(store.profile.payYear)
        let yos = store.profile.yos()
        let b = PayCalculator.compute(profile: store.profile, year: year, yos: yos)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero(b, year: year)
                    profileChips
                    if let b {
                        TabStrip(items: Pane.allCases.map { ($0, $0.rawValue) }, selection: $section)
                        Group {
                            switch section {
                            case .overview: overview(b)
                            case .basic: basicPaySection(b, year: year)
                            case .allowances: allowancesSection(b, year: year)
                            case .taxes: taxesSection(b)
                            }
                        }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    Text(year.effectiveNote)
                        .font(.caption2).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
                .animation(.snappy, value: store.profile)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("MilPay")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let b {
                        ShareLink(item: shareImage(b, year: year),
                                  subject: Text("Military pay"),
                                  message: Text(shareText(b, year: year)),
                                  preview: SharePreview("Pay breakdown", image: shareImage(b, year: year)))
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
                }
            }
            .sheet(isPresented: $showSettings) { ProfileView() }
            .sheet(isPresented: $showZIP) { ZIPSheet(zip: $store.profile.zip) }
        }
    }

    // MARK: - Hero

    private func hero(_ b: PayBreakdown?, year: PayYear) -> some View {
        @Bindable var store = store
        let p = store.profile
        return HeroCard {
            HeroSegments(items: store.years.map { ($0.year, $0.shortLabel) }, selection: $store.profile.payYear)

            HStack(alignment: .firstTextBaseline) {
                Text("\(p.grade.rawValue) · \(p.yos()) YRS · \(p.status == .active ? "ACTIVE" : p.status.rawValue.uppercased())")
                    .font(.caption.weight(.bold)).opacity(0.8)
                Spacer()
                Button { store.profile.includeTaxes.toggle() } label: {
                    Label(p.includeTaxes ? "Taxes on" : "Taxes off",
                          systemImage: p.includeTaxes ? "checkmark.circle.fill" : "circle")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.white.opacity(0.18), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if let b {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Total monthly pay").font(.subheadline).opacity(0.8)
                    Text(b.gross.usd)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: b.gross))
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Text("\((b.gross * 12).usd) annual compensation")
                        .font(.subheadline).opacity(0.85)
                        .contentTransition(.numericText(value: b.gross))
                }

                StackedBar(segments: [
                    .init(id: "Basic", value: b.basic, color: .white),
                    .init(id: "BAH", value: b.bah, color: .positive),
                    .init(id: "BAS", value: b.bas, color: .orange),
                    .init(id: "Special", value: b.specialTaxable + b.specialTaxFree, color: .purple),
                ], height: 10, onDark: true)

                HStack(spacing: 8) {
                    HeroStat(title: p.includeTaxes ? "Take-home" : "Before taxes", value: b.net.usd0)
                    HeroStat(title: "Per paycheck", value: b.perPaycheck.usd0)
                    HeroStat(title: "Tax-free", value: b.taxFree.usd0)
                }
                if year.isProjected {
                    Label("2027 is projected — Congress set a 6% / 5% ceiling, final rate not yet published.", systemImage: "sparkles")
                        .font(.caption2).opacity(0.8)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(p.grade.rawValue) isn't paid at \(p.yos()) years").font(.title3.bold())
                    Text("\(p.grade.rawValue) starts at over \(year.minimumYOS(for: p.grade)) years of service. Adjust below.")
                        .font(.subheadline).opacity(0.85)
                }
            }
        }
    }

    // MARK: - Profile chips

    private var profileChips: some View {
        @Bindable var store = store
        let p = store.profile
        return VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Your info · tap to change")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        Picker("Branch", selection: $store.profile.branch) {
                            ForEach(Branch.allCases) { Label($0.rawValue, systemImage: $0.symbol).tag($0) }
                        }
                    } label: { ChipLabel(icon: p.branch.symbol, caption: "Branch", value: p.branch.rawValue) }

                    Menu {
                        ForEach(GradeCategory.allCases) { cat in
                            Picker(cat.rawValue, selection: $store.profile.grade) {
                                ForEach(Grade.allCases.filter { $0.category == cat }) { g in
                                    Text("\(g.rawValue) · \(p.branch.title(g))").tag(g)
                                }
                            }
                            .pickerStyle(.inline)
                        }
                    } label: { ChipLabel(icon: "star.fill", caption: p.branch.title(p.grade), value: p.grade.rawValue) }

                    if p.usePEBD {
                        ChipLabel(icon: "calendar", caption: "From PEBD", value: "\(p.yos()) yrs")
                    } else {
                        Menu {
                            Picker("Years", selection: $store.profile.yearsOfService) {
                                ForEach(0...40, id: \.self) { y in
                                    Text(y == 0 ? "Under 1 year" : (y == 1 ? "1 year" : "\(y) years")).tag(y)
                                }
                            }
                        } label: { ChipLabel(icon: "calendar", caption: "Service", value: "\(p.yearsOfService) yrs") }
                    }

                    if p.status.isDrilling {
                        Menu {
                            Picker("Drills", selection: $store.profile.drillsPerMonth) {
                                ForEach(0...16, id: \.self) { Text("\($0) drills / month").tag($0) }
                            }
                        } label: { ChipLabel(icon: "figure.run", caption: "Drills / mo", value: "\(p.drillsPerMonth)") }
                    } else {
                        Button { showZIP = true } label: {
                            ChipLabel(icon: "mappin.and.ellipse", caption: mhaCaption,
                                      value: p.zip.isEmpty ? "Add ZIP" : p.zip, accent: p.zip.isEmpty)
                        }
                        .buttonStyle(.plain)
                    }

                    Button { store.profile.hasDependents.toggle() } label: {
                        ChipLabel(icon: p.hasDependents ? "person.2.fill" : "person.fill",
                                  caption: "Dependents", value: p.hasDependents ? "With" : "None")
                    }
                    .buttonStyle(.plain)

                    Menu {
                        Picker("Status", selection: $store.profile.status) {
                            ForEach(DutyStatus.allCases) { Text($0.rawValue).tag($0) }
                        }
                    } label: { ChipLabel(icon: "shield.lefthalf.filled", caption: "Status", value: p.status.rawValue) }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var mhaCaption: String {
        guard let db = BAHDatabase.shared, let m = store.profile.mhaIndex else { return "Duty ZIP" }
        let name = db.name(m)
        return String(name.prefix(22))
    }

    // MARK: - Overview

    private struct Part: Identifiable { let id: String; let icon: String; let value: Double; let color: Color; let note: String }

    private func overview(_ b: PayBreakdown) -> some View {
        let parts = [
            Part(id: store.profile.status.isDrilling ? "Drill pay" : "Basic pay", icon: "banknote", value: b.basic, color: .brandLight, note: "Taxable"),
            Part(id: "Housing (BAH)", icon: "house.fill", value: b.bah, color: .positive, note: "Tax-free"),
            Part(id: "Food (BAS)", icon: "fork.knife", value: b.bas, color: .orange, note: "Tax-free"),
            Part(id: "Special & bonus", icon: "star.circle.fill", value: b.specialTaxable + b.specialTaxFree, color: .purple, note: "Varies"),
        ]
        return VStack(spacing: 14) {
            Card {
                ForEach(parts) { part in
                    HStack(spacing: 12) {
                        Image(systemName: part.icon)
                            .font(.subheadline)
                            .foregroundStyle(part.color)
                            .frame(width: 34, height: 34)
                            .background(part.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(part.id).font(.subheadline.weight(.semibold))
                            Text("\(part.note) · \((part.value / max(b.gross, 1)).formatted(.percent.precision(.fractionLength(0))))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(part.value > 0 ? part.value.usd : "—")
                            .font(.body.weight(.semibold)).monospacedDigit()
                            .contentTransition(.numericText(value: part.value))
                    }
                    if part.id != parts.last?.id { Divider().padding(.leading, 46) }
                }
                Divider()
                HStack {
                    Text("Total").font(.headline)
                    Spacer()
                    Text(b.gross.usd).font(.headline).monospacedDigit()
                }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                quick("Annual basic pay", (b.basic * 12).usd0, "banknote")
                quick("Annual total", (b.gross * 12).usd0, "chart.bar.fill")
                quick("Tax-free share", (b.taxFree / max(b.gross, 1)).formatted(.percent.precision(.fractionLength(0))), "leaf.fill")
                quick("Civilian equivalent", b.civilianEquivalentAnnual.usd0, "briefcase.fill")
            }
            specialPaysCard
        }
    }

    private func quick(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.caption).foregroundStyle(Color.brandLight)
            Text(value).font(.title3.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var specialPaysCard: some View {
        @Bindable var store = store
        return Card(title: "Special & bonus pay") {
            ForEach($store.profile.specialPays) { $item in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        TextField("Name", text: $item.name).font(.subheadline)
                        Toggle(item.taxable ? "Taxable" : "Tax-free", isOn: $item.taxable)
                            .font(.caption2).foregroundStyle(.secondary)
                            .toggleStyle(.button).buttonStyle(.borderless)
                    }
                    TextField("Amount", value: $item.amount, format: .currency(code: "USD"))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 110)
                        .monospacedDigit()
                    Button(role: .destructive) {
                        store.profile.specialPays.removeAll { $0.id == item.id }
                    } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.red) }
                    .buttonStyle(.borderless)
                }
            }
            Menu {
                ForEach(SpecialPayPreset.all, id: \.name) { preset in
                    Button(preset.name) {
                        store.profile.specialPays.append(LineItem(name: preset.name, amount: preset.amount, taxable: preset.taxable))
                    }
                }
                Divider()
                Button("Custom…") { store.profile.specialPays.append(LineItem(name: "Special pay", amount: 0)) }
            } label: {
                Label("Add special & bonus pay", systemImage: "plus.circle.fill").font(.subheadline.weight(.semibold))
            }
        }
    }

    // MARK: - Basic pay

    private struct StepPoint: Identifiable { let id = UUID(); let yos: Int; let value: Double }

    private func basicPaySection(_ b: PayBreakdown, year: PayYear) -> some View {
        let g = store.profile.grade
        let pts: [StepPoint] = PayData.yosThresholds.enumerated().compactMap { i, t in
            guard let v = year.table[g.rawValue]?[i] else { return nil }
            return StepPoint(yos: t, value: min(v, g.isGeneralOfficer ? year.capGeneralOfficer : year.capOther))
        }
        let yos = b.yos
        let mine = year.basicPay(g, yos: yos) ?? 0
        let prior = store.years.first { $0.year == year.year - 1 }?.basicPay(g, yos: yos)
        let nextT = PayData.yosThresholds.first { $0 > yos }
        let next = nextT.flatMap { year.basicPay(g, yos: $0) }

        return VStack(spacing: 14) {
            Card(title: "\(g.rawValue) basic pay by years of service") {
                Chart {
                    ForEach(pts) { p in
                        LineMark(x: .value("YOS", p.yos), y: .value("Pay", p.value))
                            .interpolationMethod(.stepEnd)
                            .foregroundStyle(Color.brandLight)
                    }
                    PointMark(x: .value("YOS", yos), y: .value("Pay", mine))
                        .symbolSize(140)
                        .foregroundStyle(.orange)
                        .annotation(position: .top) { Text("You").font(.caption2.bold()) }
                }
                .chartXAxisLabel("Years of service")
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(d.compactUSD) } } } }
                .frame(height: 210)
            }
            Card {
                AmountRow(label: "Your monthly basic pay", amount: mine, bold: true)
                if store.profile.status.isDrilling {
                    AmountRow(label: "Per drill period", amount: mine / 30, detail: "1/30 of monthly basic")
                }
                if let prior, prior > 0 {
                    HStack {
                        Text("vs \(String(year.year - 1))").foregroundStyle(.secondary)
                        Spacer()
                        DeltaText(delta: mine - prior, percent: (mine - prior) / prior)
                    }
                }
                if let nextT, let next {
                    HStack {
                        Text("At over \(nextT) years").foregroundStyle(.secondary)
                        Spacer()
                        DeltaText(delta: next - mine, percent: mine > 0 ? (next - mine) / mine : nil)
                    }
                }
            }
        }
    }

    // MARK: - Allowances

    private struct BAHPoint: Identifiable { let id = UUID(); let year: String; let value: Double }

    private func allowancesSection(_ b: PayBreakdown, year: PayYear) -> some View {
        @Bindable var store = store
        let p = store.profile
        let db = BAHDatabase.shared
        let history: [BAHPoint] = (db?.availableYears ?? []).compactMap { y in
            guard let m = p.mhaIndex, let r = db?.rate(year: y, mha: m, grade: p.grade, dependents: p.hasDependents) else { return nil }
            return BAHPoint(year: String(y), value: r)
        }

        return VStack(spacing: 14) {
            Card(title: "Housing (BAH)") {
                if p.status.isDrilling {
                    Text("BAH isn't paid for drill periods. On orders over 30 days you'd receive full BAH for your ZIP.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Toggle("Use ZIP lookup", isOn: $store.profile.bahAuto)
                    if p.bahAuto {
                        if let db, let m = p.mhaIndex {
                            LabeledContent("Housing area", value: "\(db.name(m)) (\(db.code(m)))")
                            AmountRow(label: "\(p.grade.rawValue) \(p.hasDependents ? "with" : "without") dependents", amount: b.bah, bold: true)
                        } else {
                            Text("Enter your duty station ZIP above.").font(.subheadline).foregroundStyle(.secondary)
                        }
                    } else {
                        LabeledContent("Monthly BAH") {
                            TextField("BAH", value: $store.profile.bahMonthly, format: .currency(code: "USD"))
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        }
                    }
                }
            }
            if history.count > 1 {
                Card(title: "BAH trend for your ZIP") {
                    Chart(history) { h in
                        BarMark(x: .value("Year", h.year), y: .value("BAH", h.value))
                            .foregroundStyle(Color.green.gradient)
                            .cornerRadius(5)
                            .annotation(position: .top) { Text(h.value.usd0).font(.caption2).monospacedDigit() }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 160)
                }
            }
            Card(title: "Food (BAS)") {
                if p.status.isDrilling {
                    Text("BAS isn't paid for drill periods.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Toggle("Receives BAS", isOn: $store.profile.receivesBAS)
                    AmountRow(label: p.grade.isEnlisted ? "Enlisted rate" : "Officer rate", amount: year.bas(for: p.grade), bold: true)
                }
            }
        }
    }

    // MARK: - Taxes

    private func taxesSection(_ b: PayBreakdown) -> some View {
        @Bindable var store = store
        let p = store.profile
        let st = StateTax.find(p.stateCode)

        return VStack(spacing: 14) {
            Card {
                Toggle(isOn: $store.profile.includeTaxes) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Include taxes").font(.headline)
                        Text(p.includeTaxes ? "Take-home is after federal, FICA and state tax." : "Showing pay before any taxes.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            if p.includeTaxes {
                Card(title: "Federal — Form W-4") {
                    Picker("W-4 version", selection: $store.profile.w4Legacy) {
                        Text("2020 or later").tag(false)
                        Text("2019 or earlier").tag(true)
                    }
                    .pickerStyle(.segmented)

                    if p.w4Legacy {
                        Picker("Marital status", selection: $store.profile.legacyMarried) {
                            Text("Single").tag(false)
                            Text("Married").tag(true)
                        }
                        .pickerStyle(.segmented)
                        intStepper("Allowances", $store.profile.legacyAllowances, 0...20)
                    } else {
                        Picker("Filing status (Step 1c)", selection: $store.profile.filingStatus) {
                            ForEach(FilingStatus.allCases) { Text($0.short).tag($0) }
                        }
                        Toggle("Step 2: multiple jobs / spouse works", isOn: $store.profile.w4Step2)
                        intStepper("Step 3: children under 17", $store.profile.w4Children, 0...12, note: "$2,200 each")
                        intStepper("Step 3: other dependents", $store.profile.w4OtherDependents, 0...12, note: "$500 each")
                        moneyRow("Step 4(a): other income / yr", $store.profile.w4OtherIncome)
                        moneyRow("Step 4(b): deductions / yr", $store.profile.w4Deductions)
                    }
                    moneyRow(p.w4Legacy ? "Additional withholding / mo" : "Step 4(c): extra withholding / mo", $store.profile.w4ExtraMonthly)
                    Toggle("Exempt from withholding", isOn: $store.profile.w4Exempt)
                    Text("Matches IRS Pub. 15-T percentage method, the same method DFAS uses for your LES.")
                        .font(.caption2).foregroundStyle(.secondary)
                }

                Card(title: "State — legal residence (HOR/SLR)") {
                    Picker("State", selection: $store.profile.stateCode) {
                        Text("Select…").tag("")
                        ForEach(StateTax.all) { s in Text(s.name).tag(s.code) }
                    }
                    if let st {
                        Label(st.summary, systemImage: st.treatment == .taxed ? "exclamationmark.circle.fill" : "checkmark.seal.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(st.treatment == .taxed ? Color.orange : Color.green)
                        Text(st.note).font(.caption).foregroundStyle(.secondary)
                        if st.treatment == .exemptIfStationedOutside {
                            Toggle(isOn: Binding(
                                get: { store.profile.isStationedInHomeState },
                                set: { store.profile.stationedInStateOverride = $0 })) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Stationed in \(st.name)")
                                    if let d = p.dutyState, p.stationedInStateOverride == nil {
                                        Text("Auto from duty ZIP (\(d))").font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        if st.treatment == .taxed || st.treatment == .exemptIfStationedOutside {
                            Text("Uses the federal filing status and dependents above. Estimated annual liability ÷ 12.")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    pctRow(p.stateCode == "MD" ? "County / local tax" : "Local income tax", $store.profile.localTaxPct, 0...5, 0.05)
                }

                Card(title: "Estimated monthly taxes") {
                    AmountRow(label: "Federal income tax", amount: b.federal,
                              detail: b.marginalRate > 0 ? "\(b.marginalRate.formatted(.percent)) bracket" : nil, negative: true)
                    AmountRow(label: "Social Security (6.2%)", amount: b.socialSecurity, negative: true)
                    AmountRow(label: "Medicare (1.45%)", amount: b.medicare, negative: true)
                    AmountRow(label: st.map { "\($0.name) tax" } ?? "State tax", amount: b.state - b.local, negative: true)
                    if b.local > 0 { AmountRow(label: "Local tax", amount: b.local, negative: true) }
                    Divider()
                    AmountRow(label: "Total taxes", amount: b.taxes, negative: true, bold: true)
                    HStack {
                        Text("Effective rate on gross pay").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text((b.taxes / max(b.gross, 1)).formatted(.percent.precision(.fractionLength(1))))
                            .font(.caption.weight(.semibold)).monospacedDigit()
                    }
                }
            }

            Card(title: "Other deductions") {
                pctRow("TSP Traditional (pre-tax)", $store.profile.tspTraditionalPct, 0...100, 1)
                pctRow("TSP Roth", $store.profile.tspRothPct, 0...100, 1)
                moneyRow("SGLI / month", $store.profile.sgliMonthly)
                if b.tspTraditional > 0 { AmountRow(label: "TSP Traditional", amount: b.tspTraditional, negative: true) }
                if b.tspRoth > 0 { AmountRow(label: "TSP Roth", amount: b.tspRoth, negative: true) }
                ForEach(p.otherDeductions) { AmountRow(label: $0.name, amount: $0.amount, negative: true) }
                Divider()
                AmountRow(label: p.includeTaxes ? "Take-home / month" : "Take-home before taxes", amount: b.net, bold: true)
                AmountRow(label: "Per paycheck (1st & 15th)", amount: b.perPaycheck)
            }
        }
    }

    private func intStepper(_ title: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, note: String? = nil) -> some View {
        Stepper(value: value, in: range) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    if let note { Text(note).font(.caption2).foregroundStyle(.secondary) }
                }
                Spacer()
                Text("\(value.wrappedValue)").monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func moneyRow(_ title: String, _ value: Binding<Double>) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .currency(code: "USD"))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                .frame(maxWidth: 130)
        }
    }

    private func pctRow(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double) -> some View {
        Stepper(value: value, in: range, step: step) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue.formatted(.number.precision(.fractionLength(0...2))))%")
                    .monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Sharing

    @MainActor
    private func shareImage(_ b: PayBreakdown, year: PayYear) -> Image {
        let r = ImageRenderer(content: ShareCard(b: b, year: year, profile: store.profile).frame(width: 390))
        r.scale = 3
        return r.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "dollarsign.circle")
    }

    private func shareText(_ b: PayBreakdown, year: PayYear) -> String {
        let p = store.profile
        var lines = ["\(p.branch.rawValue) \(p.grade.rawValue), \(b.yos) YOS — \(year.label)", "Basic pay: \(b.basic.usd)"]
        if b.bas > 0 { lines.append("BAS: \(b.bas.usd)") }
        if b.bah > 0 { lines.append("BAH: \(b.bah.usd)") }
        lines += ["Total: \(b.gross.usd)/mo (\((b.gross * 12).usd0)/yr)", "Est. take-home: \(b.net.usd)/mo"]
        return lines.joined(separator: "\n")
    }
}

// MARK: - Input tiles

struct FieldTile<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            content
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct MenuValue: View {
    let text: String
    var sub: String? = nil
    var chevron = true

    var body: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                Text(text).font(.headline).foregroundStyle(.primary).lineLimit(1)
                if let sub { Text(sub).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if chevron { Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(.secondary) }
        }
        .contentShape(Rectangle())
    }
}
