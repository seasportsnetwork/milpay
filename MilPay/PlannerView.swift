import SwiftUI
import Charts

struct PlannerView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case career = "Career", retirement = "Retirement", tsp = "TSP"
        var id: String { rawValue }
    }

    @Environment(AppStore.self) private var store
    @State private var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: "uiTestPlanner") ?? "") ?? .career

    var body: some View {
        let rows = Planner.career(store.profile)
        let ret = Planner.retirement(store.profile, career: rows)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    switch mode {
                    case .career: CareerSection(rows: rows)
                    case .retirement: RetirementSection(result: ret)
                    case .tsp: TSPSection(rows: rows, result: ret)
                    }

                    Text("Projections in today's pay tables grown by your raise assumption. Estimates only.")
                        .font(.caption2).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
            }
            .navigationTitle("Planner")
        }
    }
}

// MARK: - Shared controls

private struct IntStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var suffix = ""
    var body: some View {
        Stepper(value: $value, in: range) {
            HStack { Text(title); Spacer(); Text("\(value)\(suffix)").monospacedDigit().foregroundStyle(.secondary) }
        }
    }
}

private struct PctStepper: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step = 0.25
    var body: some View {
        Stepper(value: $value, in: range, step: step) {
            HStack {
                Text(title); Spacer()
                Text("\(value.formatted(.number.precision(.fractionLength(0...2))))%").monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Career

private struct CareerSection: View {
    @Environment(AppStore.self) private var store
    let rows: [CareerYear]
    @State private var showEditor = false

    var body: some View {
        @Bindable var store = store
        let promos = Planner.effectivePromotions(store.profile)

        VStack(spacing: 16) {
            Card(title: "Assumptions") {
                IntStepper(title: "Career length", value: $store.profile.careerLengthYOS, range: 1...40, suffix: " yrs")
                PctStepper(title: "Annual pay raise", value: $store.profile.annualRaisePct, range: 0...10)
                Button {
                    if store.profile.promotions.isEmpty { store.profile.promotions = promos }
                    showEditor = true
                } label: {
                    HStack {
                        Label("Promotions", systemImage: "chevron.up.2")
                        Spacer()
                        Text(store.profile.promotions.isEmpty ? "Typical timeline" : "\(promos.count) custom")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
                if !promos.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(promos) { p in
                                Text("\(p.grade.rawValue) @ \(p.atYOS)")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(Color.brandLight.opacity(0.15), in: Capsule())
                            }
                        }
                    }
                }
            }

            if let last = rows.last {
                Card {
                    HStack(alignment: .top) {
                        stat("Career earnings", last.cumulative, sub: "basic + BAS + BAH")
                        Spacer()
                        stat("Final year", last.annualTotal, sub: "\(last.grade.rawValue) at \(last.yos) YOS")
                    }
                }
            }

            Card(title: "Annual compensation") {
                Chart {
                    ForEach(rows) { r in
                        AreaMark(x: .value("YOS", r.yos), y: .value("Basic", r.annualBasic))
                            .foregroundStyle(Color.brand.opacity(0.35))
                            .interpolationMethod(.stepEnd)
                        LineMark(x: .value("YOS", r.yos), y: .value("Total", r.annualTotal))
                            .foregroundStyle(Color.brandLight)
                            .interpolationMethod(.stepEnd)
                    }
                    ForEach(rows.filter { r in Planner.effectivePromotions(store.profile).contains { $0.atYOS == r.yos } }) { r in
                        PointMark(x: .value("YOS", r.yos), y: .value("Total", r.annualTotal))
                            .foregroundStyle(.orange)
                            .annotation(position: .top) { Text(r.grade.rawValue).font(.caption2.bold()) }
                    }
                }
                .chartXAxisLabel("Years of service")
                .chartXScale(domain: (rows.first?.yos ?? 0)...max((rows.last?.yos ?? 1), (rows.first?.yos ?? 0) + 1))
                .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(d.compactUSD) } } } }
                .frame(height: 220)
                HStack(spacing: 14) {
                    legend(Color.brand.opacity(0.35), "Basic pay")
                    legend(Color.brandLight, "Basic + BAS + BAH")
                    legend(.orange, "Promotion")
                }
                .font(.caption2)
            }

            Card(title: "Year by year") {
                ForEach(rows) { r in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(String(r.calendarYear)) · \(r.yos) YOS").font(.subheadline.weight(.semibold))
                            Text("\(r.grade.rawValue) · age \(r.age)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(r.annualTotal.usd0).monospacedDigit()
                            Text("\(r.monthlyBasic.usd0)/mo basic").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    if r.id != rows.last?.id { Divider() }
                }
            }
        }
        .sheet(isPresented: $showEditor) { PromotionEditor() }
    }

    private func stat(_ title: String, _ v: Double, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(v.usd0).font(.title3.bold()).monospacedDigit()
            Text(sub).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Circle().fill(c).frame(width: 8, height: 8); Text(t) }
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

// MARK: - Retirement

private struct RetirementSection: View {
    @Environment(AppStore.self) private var store
    let result: RetirementResult

    var body: some View {
        @Bindable var store = store
        VStack(spacing: 16) {
            Card(title: "Assumptions") {
                IntStepper(title: "Retire at", value: $store.profile.careerLengthYOS, range: 1...40, suffix: " YOS")
                IntStepper(title: "Age when you joined", value: $store.profile.entryAge, range: 17...45)
                IntStepper(title: "Plan to age", value: $store.profile.lifeExpectancy, range: 60...105)
                PctStepper(title: "Retirement COLA", value: $store.profile.colaPct, range: 0...6)
                Picker("Your system", selection: $store.profile.retirementSystem) {
                    ForEach(RetirementSystem.allCases) { Text($0.rawValue).tag($0) }
                }
            }

            if !result.eligible {
                Card {
                    Label("No pension before 20 years of service.", systemImage: "info.circle")
                        .font(.subheadline)
                    Text("Under BRS you still keep the government TSP contributions (shown below).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            Card(title: "High-3 average") {
                HStack {
                    VStack(alignment: .leading) {
                        Text(result.high3.usd0 + " / mo").font(.title2.bold()).monospacedDigit()
                        Text("Final grade \(result.finalGrade.rawValue) · retire at age \(result.retireAge)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }

            HStack(alignment: .top, spacing: 12) {
                optionCard(result.legacy, highlight: store.profile.retirementSystem == .high3)
                optionCard(result.brs, highlight: store.profile.retirementSystem == .brs)
            }

            Card(title: "Lifetime value (to age \(store.profile.lifeExpectancy))") {
                Chart {
                    ForEach([result.legacy, result.brs]) { o in
                        BarMark(x: .value("System", o.system == .brs ? "BRS" : "High-3"), y: .value("Pension", o.lifetime))
                            .foregroundStyle(by: .value("Part", "Pension"))
                        BarMark(x: .value("System", o.system == .brs ? "BRS" : "High-3"), y: .value("TSP", o.tspAtRetirement))
                            .foregroundStyle(by: .value("Part", "TSP at retirement"))
                    }
                }
                .chartForegroundStyleScale(["Pension": Color.brand, "TSP at retirement": Color.green])
                .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(d.compactUSD) } } } }
                .frame(height: 220)
                let diff = result.brs.total - result.legacy.total
                Text(diff >= 0
                     ? "BRS comes out \(diff.usd0) ahead under these assumptions."
                     : "Legacy High-3 comes out \((-diff).usd0) ahead under these assumptions.")
                    .font(.subheadline.weight(.semibold))
                Text("Pension totals aren't discounted for inflation; TSP is your projected balance at retirement, including BRS government contributions. BRS lump-sum and continuation pay options aren't modeled.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func optionCard(_ o: PensionOption, highlight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(o.system == .brs ? "BRS" : "High-3").font(.headline)
                Spacer()
                if highlight { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.brandLight) }
            }
            Text("\(o.multiplier.formatted(.percent.precision(.fractionLength(0...1)))) of High-3")
                .font(.caption).foregroundStyle(.secondary)
            Text(o.monthly.usd0).font(.title3.bold()).monospacedDigit()
            Text("per month").font(.caption2).foregroundStyle(.secondary)
            Divider()
            Text("\(o.annual.usd0)/yr").font(.subheadline).monospacedDigit()
            Text("TSP \(o.tspAtRetirement.usd0)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(highlight ? Color.brandLight : .clear, lineWidth: 2))
    }
}

// MARK: - TSP

private struct TSPSection: View {
    @Environment(AppStore.self) private var store
    let rows: [CareerYear]
    let result: RetirementResult

    private struct Pt: Identifiable { let id = UUID(); let age: Int; let value: Double; let series: String }

    var body: some View {
        @Bindable var store = store
        let isBRS = store.profile.retirementSystem == .brs
        let memberPct = store.profile.tspTraditionalPct + store.profile.tspRothPct
        let govRate = Planner.brsAgencyRate(memberPct: memberPct, yos: store.profile.yos())
        let pts: [Pt] = rows.flatMap { r in
            [Pt(age: r.age, value: r.tspMemberOnly, series: "Your contributions"),
             Pt(age: r.age, value: r.tspWithGov, series: "With BRS match")]
        }.filter { isBRS || $0.series == "Your contributions" }
        let final = isBRS ? (rows.last?.tspWithGov ?? 0) : (rows.last?.tspMemberOnly ?? 0)
        let at60 = Planner.grow(final, years: 60 - result.retireAge, rate: store.profile.tspReturnPct)

        VStack(spacing: 16) {
            Card(title: "Inputs") {
                LabeledContent("Current balance") {
                    TextField("Balance", value: $store.profile.tspBalance, format: .currency(code: "USD"))
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                PctStepper(title: "Annual return", value: $store.profile.tspReturnPct, range: 0...12)
                LabeledContent("You contribute", value: "\(memberPct.formatted())% of basic")
                if isBRS {
                    LabeledContent("Government adds", value: govRate.formatted(.percent.precision(.fractionLength(0...1))))
                    if memberPct < 5 {
                        Label("Contribute at least 5% to get the full 4% BRS match.", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                Text("Change contribution % in Profile → Deductions.").font(.caption2).foregroundStyle(.secondary)
            }

            Card {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("At retirement (age \(result.retireAge))").font(.caption).foregroundStyle(.secondary)
                        Text(final.usd0).font(.title2.bold()).monospacedDigit()
                    }
                    Spacer()
                    if result.retireAge < 60 {
                        VStack(alignment: .trailing, spacing: 3) {
                            Text("Left to grow to 60").font(.caption).foregroundStyle(.secondary)
                            Text(at60.usd0).font(.title2.bold()).monospacedDigit().foregroundStyle(.green)
                        }
                    }
                }
            }

            Card(title: "Projected balance") {
                Chart(pts) { p in
                    LineMark(x: .value("Age", p.age), y: .value("Balance", p.value))
                        .foregroundStyle(by: .value("Series", p.series))
                }
                .chartForegroundStyleScale(["Your contributions": Color.brandLight, "With BRS match": Color.green])
                .chartXAxisLabel("Age")
                .chartXScale(domain: (rows.first?.age ?? 0)...max((rows.last?.age ?? 1), (rows.first?.age ?? 0) + 1))
                .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(d.compactUSD) } } } }
                .frame(height: 230)
                if isBRS, let last = rows.last {
                    Text("Government contributions add \((last.tspWithGov - last.tspMemberOnly).usd0) by retirement.")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
    }
}
