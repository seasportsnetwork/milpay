import SwiftUI
import Charts

struct PlannerView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case career = "Career", retirement = "Retirement", tsp = "TSP", pcs = "PCS Move"
        var id: String { rawValue }
        var tab: String {
            switch self { case .career: return "Earnings"; case .retirement: return "Pension"; case .tsp: return "TSP"; case .pcs: return "PCS Move" }
        }
        var icon: String {
            switch self { case .career: return "chart.line.uptrend.xyaxis"; case .retirement: return "building.columns.fill"; case .tsp: return "banknote.fill"; case .pcs: return "shippingbox.fill" }
        }
        var explainer: String {
            switch self {
            case .career: return "How much you'll earn from today until you leave, including promotions and yearly raises."
            case .retirement: return "Your monthly military pension if you serve 20+ years — Blended Retirement (BRS) vs. the old High-3 system."
            case .tsp: return "How big your Thrift Savings Plan (your 401k) could be when you get out, including the BRS government match."
            case .pcs: return "How your pay changes if you move — stateside (BAH, state tax) or overseas (OHA, COLA)."
            }
        }
    }

    @Environment(AppStore.self) private var store
    @State private var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: "uiTestPlanner") ?? "") ?? .career
    @State private var showPromotions = false
    @State private var showYears = false

    var body: some View {
        let rows = Planner.career(store.profile)
        let ret = Planner.retirement(store.profile, career: rows)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    modePicker
                    Label(mode.explainer, systemImage: "info.circle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if mode == .pcs {
                        CompareView(modes: [.move], embedded: true)
                    } else {
                        switch mode {
                        case .career: careerHero(rows)
                        case .retirement: retirementHero(ret)
                        default: tspHero(rows, ret)
                        }
                        SectionLabel(text: "Adjust your plan")
                        Group {
                            switch mode {
                            case .career: careerBody(rows)
                            case .retirement: retirementBody(ret)
                            default: tspBody(rows, ret)
                            }
                        }
                        .transition(.opacity)
                    }
                    Text("Projection uses 2026 pay tables grown by your raise assumption. Estimates only.")
                        .font(.caption2).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
                .animation(.snappy, value: store.profile)
            }
            .navigationTitle("Planner")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showPromotions) { PromotionEditor() }
        }
    }

    private var modePicker: some View {
        HStack(spacing: 8) {
            ForEach(Mode.allCases) { m in
                let on = m == mode
                Button { withAnimation(.snappy) { mode = m } } label: {
                    VStack(spacing: 4) {
                        Image(systemName: m.icon).font(.headline)
                        Text(m.tab).font(.caption.weight(.semibold))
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

    // MARK: - Shared tiles

    private var careerTiles: some View {
        @Bindable var store = store
        let p = store.profile
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            StepperTile(label: "Serve until", value: "\(p.careerLengthYOS) yrs",
                        sub: "age \(p.entryAge + p.careerLengthYOS)",
                        minus: { store.profile.careerLengthYOS = max(1, p.careerLengthYOS - 1) },
                        plus: { store.profile.careerLengthYOS = min(40, p.careerLengthYOS + 1) })
            StepperTile(label: "Raise per year", value: "\(p.annualRaisePct.formatted(.number.precision(.fractionLength(1))))%",
                        minus: { store.profile.annualRaisePct = max(0, p.annualRaisePct - 0.5) },
                        plus: { store.profile.annualRaisePct = min(10, p.annualRaisePct + 0.5) })
        }
    }

    // MARK: - Career

    private func careerHero(_ rows: [CareerYear]) -> some View {
        HeroCard {
            Text("CAREER EARNINGS").font(.caption.weight(.bold)).opacity(0.8)
            Text((rows.last?.cumulative ?? 0).usd0)
                .font(.system(size: 42, weight: .bold, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText(value: rows.last?.cumulative ?? 0))
                .minimumScaleFactor(0.6).lineLimit(1)
            Text("Basic pay + BAS + BAH from now through \(store.profile.careerLengthYOS) years of service")
                .font(.caption).opacity(0.8)
            HStack(spacing: 8) {
                HeroStat(title: "Final grade", value: rows.last?.grade.rawValue ?? store.profile.grade.rawValue)
                HeroStat(title: "Final year", value: (rows.last?.annualTotal ?? 0).compactUSD)
                HeroStat(title: "Years left", value: "\(rows.count)")
            }
        }
    }

    private func careerBody(_ rows: [CareerYear]) -> some View {
        let promos = Planner.effectivePromotions(store.profile)
        return VStack(spacing: 14) {
            careerTiles

            Button {
                if store.profile.promotions.isEmpty { store.profile.promotions = promos }
                showPromotions = true
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Promotion timeline", systemImage: "chevron.up.2").font(.headline)
                        Spacer()
                        Text(store.profile.promotions.isEmpty ? "Typical" : "Custom")
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    if promos.isEmpty {
                        Text("No promotions planned — tap to add.").font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 0) {
                                timelineStop(store.profile.grade.rawValue, "now", first: true)
                                ForEach(promos) { p in timelineStop(p.grade.rawValue, "yr \(p.atYOS)", first: false) }
                            }
                        }
                    }
                }
                .padding(14)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)

            Card(title: "Pay each year") {
                Chart {
                    ForEach(rows) { r in
                        AreaMark(x: .value("YOS", r.yos), y: .value("Total", r.annualTotal))
                            .foregroundStyle(LinearGradient(colors: [Color.brandLight.opacity(0.35), Color.brandLight.opacity(0.02)],
                                                            startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.stepEnd)
                        LineMark(x: .value("YOS", r.yos), y: .value("Total", r.annualTotal))
                            .foregroundStyle(Color.brandLight)
                            .interpolationMethod(.stepEnd)
                    }
                    ForEach(rows.filter { r in promos.contains { $0.atYOS == r.yos } }) { r in
                        PointMark(x: .value("YOS", r.yos), y: .value("Total", r.annualTotal))
                            .foregroundStyle(.orange)
                            .symbolSize(70)
                            .annotation(position: .top) { Text(r.grade.rawValue).font(.caption2.bold()) }
                    }
                }
                .chartXScale(domain: (rows.first?.yos ?? 0)...max(rows.last?.yos ?? 1, (rows.first?.yos ?? 0) + 1))
                .chartXAxisLabel("Years of service")
                .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(d.compactUSD) } } } }
                .frame(height: 200)
            }

            DisclosureGroup(isExpanded: $showYears) {
                VStack(spacing: 0) {
                    ForEach(rows) { r in
                        HStack {
                            Text(String(r.calendarYear)).font(.subheadline.weight(.semibold)).frame(width: 48, alignment: .leading)
                            Text("\(r.grade.rawValue) · \(r.yos) yrs").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Text(r.annualTotal.usd0).font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        .padding(.vertical, 8)
                        if r.id != rows.last?.id { Divider() }
                    }
                }
                .padding(.top, 6)
            } label: {
                Label("Year-by-year detail", systemImage: "list.bullet").font(.headline)
            }
            .padding(14)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func timelineStop(_ grade: String, _ when: String, first: Bool) -> some View {
        HStack(spacing: 0) {
            if !first { Rectangle().fill(Color.brandLight.opacity(0.4)).frame(width: 18, height: 2) }
            VStack(spacing: 2) {
                Text(grade).font(.caption.weight(.bold))
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(first ? Color.brandLight : Color.brandLight.opacity(0.15), in: Capsule())
                    .foregroundStyle(first ? Color.white : Color.brandLight)
                Text(when).font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Retirement

    private func retirementHero(_ r: RetirementResult) -> some View {
        let brsWins = r.brs.total >= r.legacy.total
        return HeroCard {
            Text(r.eligible ? "MONTHLY PENSION AT \(r.yos) YEARS" : "NO PENSION BEFORE 20 YEARS")
                .font(.caption.weight(.bold)).opacity(0.8)
            HStack(spacing: 10) {
                pensionSide("BRS", r.brs, winner: brsWins, mine: store.profile.retirementSystem == .brs)
                pensionSide("High-3", r.legacy, winner: !brsWins, mine: store.profile.retirementSystem == .high3)
            }
            Text("High-3 average \(r.high3.usd0)/mo · retire at age \(r.retireAge) as \(r.finalGrade.rawValue)")
                .font(.caption).opacity(0.85)
        }
    }

    private func pensionSide(_ name: String, _ o: PensionOption, winner: Bool, mine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(name).font(.subheadline.weight(.bold))
                if mine { Text("YOU").font(.system(size: 9, weight: .heavy)).padding(.horizontal, 5).padding(.vertical, 2)
                    .background(.white.opacity(0.25), in: Capsule()) }
                Spacer()
                if winner { Image(systemName: "crown.fill").font(.caption).foregroundStyle(.yellow) }
            }
            Text(o.monthly.usd0).font(.title.weight(.bold)).monospacedDigit()
                .contentTransition(.numericText(value: o.monthly))
                .lineLimit(1).minimumScaleFactor(0.6)
            Text("\(o.multiplier.formatted(.percent.precision(.fractionLength(0...1)))) of High-3")
                .font(.caption2).opacity(0.8)
            Text("+ TSP \(o.tspAtRetirement.compactUSD)").font(.caption2.weight(.semibold)).opacity(0.9)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(winner ? 0.2 : 0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(winner ? 0.5 : 0), lineWidth: 1.5))
    }

    private func retirementBody(_ r: RetirementResult) -> some View {
        @Bindable var store = store
        let p = store.profile
        let diff = r.brs.total - r.legacy.total
        return VStack(spacing: 14) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                StepperTile(label: "Retire at", value: "\(p.careerLengthYOS) yrs",
                            minus: { store.profile.careerLengthYOS = max(1, p.careerLengthYOS - 1) },
                            plus: { store.profile.careerLengthYOS = min(40, p.careerLengthYOS + 1) })
                StepperTile(label: "Age you joined", value: "\(p.entryAge)",
                            minus: { store.profile.entryAge = max(17, p.entryAge - 1) },
                            plus: { store.profile.entryAge = min(45, p.entryAge + 1) })
                StepperTile(label: "Plan to age", value: "\(p.lifeExpectancy)",
                            minus: { store.profile.lifeExpectancy = max(60, p.lifeExpectancy - 1) },
                            plus: { store.profile.lifeExpectancy = min(105, p.lifeExpectancy + 1) })
                StepperTile(label: "Yearly COLA", value: "\(p.colaPct.formatted(.number.precision(.fractionLength(1))))%",
                            minus: { store.profile.colaPct = max(0, p.colaPct - 0.5) },
                            plus: { store.profile.colaPct = min(6, p.colaPct + 0.5) })
            }

            Card {
                Picker("Your system", selection: $store.profile.retirementSystem) {
                    ForEach(RetirementSystem.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(diff >= 0
                     ? "BRS comes out \(diff.usd0) ahead to age \(p.lifeExpectancy), counting the government's TSP match."
                     : "High-3 comes out \((-diff).usd0) ahead to age \(p.lifeExpectancy), even after BRS's TSP match.")
                    .font(.subheadline.weight(.semibold))
            }

            Card(title: "Lifetime value") {
                Chart {
                    ForEach([r.brs, r.legacy]) { o in
                        BarMark(x: .value("Amount", o.lifetime), y: .value("System", o.system == .brs ? "BRS" : "High-3"))
                            .foregroundStyle(by: .value("Part", "Pension to age \(p.lifeExpectancy)"))
                        BarMark(x: .value("Amount", o.tspAtRetirement), y: .value("System", o.system == .brs ? "BRS" : "High-3"))
                            .foregroundStyle(by: .value("Part", "TSP at retirement"))
                    }
                }
                .chartForegroundStyleScale(["Pension to age \(p.lifeExpectancy)": Color.brandLight, "TSP at retirement": Color.positive])
                .chartXAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(d.compactUSD) } } } }
                .chartLegend(position: .top, alignment: .leading)
                .frame(height: 150)
                Text("Pension isn't discounted for inflation. BRS lump-sum and continuation pay aren't modeled.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - TSP

    private func tspHero(_ rows: [CareerYear], _ r: RetirementResult) -> some View {
        let isBRS = store.profile.retirementSystem == .brs
        let final = isBRS ? (rows.last?.tspWithGov ?? 0) : (rows.last?.tspMemberOnly ?? 0)
        let at60 = Planner.grow(final, years: 60 - r.retireAge, rate: store.profile.tspReturnPct)
        let gov = (rows.last?.tspWithGov ?? 0) - (rows.last?.tspMemberOnly ?? 0)
        return HeroCard {
            Text("TSP AT RETIREMENT · AGE \(r.retireAge)").font(.caption.weight(.bold)).opacity(0.8)
            Text(final.usd0)
                .font(.system(size: 42, weight: .bold, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText(value: final))
                .minimumScaleFactor(0.6).lineLimit(1)
            HStack(spacing: 8) {
                HeroStat(title: r.retireAge < 60 ? "Grown to 60" : "At retirement", value: (r.retireAge < 60 ? at60 : final).compactUSD, tint: .positive)
                HeroStat(title: "Gov't match", value: isBRS ? gov.compactUSD : "None")
                HeroStat(title: "Return", value: "\(store.profile.tspReturnPct.formatted(.number.precision(.fractionLength(1))))%")
            }
        }
    }

    private struct Pt: Identifiable { let id = UUID(); let age: Int; let value: Double; let series: String }

    private func tspBody(_ rows: [CareerYear], _ r: RetirementResult) -> some View {
        @Bindable var store = store
        let p = store.profile
        let isBRS = p.retirementSystem == .brs
        let memberPct = p.tspTraditionalPct + p.tspRothPct
        let govRate = Planner.brsAgencyRate(memberPct: memberPct, yos: p.yos())
        let pts: [Pt] = rows.flatMap { row -> [Pt] in
            var a = [Pt(age: row.age, value: row.tspMemberOnly, series: "Your money")]
            if isBRS { a.append(Pt(age: row.age, value: row.tspWithGov, series: "With BRS match")) }
            return a
        }
        return VStack(spacing: 14) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                StepperTile(label: "You contribute", value: "\(memberPct.formatted())%", sub: "of basic pay",
                            minus: { store.profile.tspTraditionalPct = max(0, p.tspTraditionalPct - 1) },
                            plus: { store.profile.tspTraditionalPct = min(100, p.tspTraditionalPct + 1) })
                StepperTile(label: "Annual return", value: "\(p.tspReturnPct.formatted(.number.precision(.fractionLength(1))))%",
                            minus: { store.profile.tspReturnPct = max(0, p.tspReturnPct - 0.5) },
                            plus: { store.profile.tspReturnPct = min(12, p.tspReturnPct + 0.5) })
            }
            Card {
                LabeledContent("Current balance") {
                    TextField("Balance", value: $store.profile.tspBalance, format: .currency(code: "USD"))
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).font(.headline)
                }
                if isBRS {
                    HStack {
                        Text("Government adds").foregroundStyle(.secondary)
                        Spacer()
                        Text(govRate.formatted(.percent.precision(.fractionLength(0...1)))).font(.headline)
                    }
                    if memberPct < 5 {
                        Label("Put in at least 5% to get the full 4% BRS match.", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                    }
                }
            }
            Card(title: "Growth") {
                Chart(pts) { pt in
                    LineMark(x: .value("Age", pt.age), y: .value("Balance", pt.value))
                        .foregroundStyle(by: .value("Series", pt.series))
                        .interpolationMethod(.catmullRom)
                }
                .chartForegroundStyleScale(["Your money": Color.brandLight, "With BRS match": Color.positive])
                .chartXScale(domain: (rows.first?.age ?? 0)...max(rows.last?.age ?? 1, (rows.first?.age ?? 0) + 1))
                .chartXAxisLabel("Age")
                .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(d.compactUSD) } } } }
                .chartLegend(position: .top, alignment: .leading)
                .frame(height: 210)
            }
        }
    }
}

private struct PromotionEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section {
                    ForEach($store.profile.promotions) { $p in
                        HStack {
                            Picker("Grade", selection: $p.grade) {
                                ForEach(Grade.allCases.sorted { $0.level < $1.level }) { Text($0.rawValue).tag($0) }
                            }
                            .labelsHidden()
                            Spacer()
                            Stepper("at \(p.atYOS) YOS", value: $p.atYOS, in: 0...40)
                                .fixedSize()
                        }
                    }
                    .onDelete { store.profile.promotions.remove(atOffsets: $0) }
                    Button {
                        let last = store.profile.promotions.max { $0.atYOS < $1.atYOS }
                        let g = last?.grade ?? store.profile.grade
                        let next = Grade.allCases.filter { $0.level > g.level && $0.category == g.category }
                            .min { $0.level < $1.level } ?? g
                        store.profile.promotions.append(Promotion(grade: next, atYOS: (last?.atYOS ?? store.profile.yos()) + 4))
                    } label: {
                        Label("Add promotion", systemImage: "plus.circle.fill")
                    }
                } footer: {
                    Text("Pin-on years of service for each future grade.")
                }
                Section {
                    Button("Reset to typical timeline", role: .destructive) {
                        store.profile.promotions = Planner.typicalPromotions(from: store.profile.grade, yos: store.profile.yos())
                    }
                }
            }
            .navigationTitle("Promotions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
