import SwiftUI
import Charts

struct CompareView: View {
    @Environment(AppStore.self) private var store
    @State private var holdYOS = true

    var body: some View {
        @Bindable var store = store
        let from = store.profile.compareFromYear
        let to = store.profile.compareToYear
        let a = store.breakdown(from, holdYOS: holdYOS)
        let b = store.breakdown(to, holdYOS: holdYOS)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Card {
                        HStack {
                            yearMenu("From", selection: $store.profile.compareFromYear)
                            Image(systemName: "arrow.right").foregroundStyle(.secondary)
                            yearMenu("To", selection: $store.profile.compareToYear)
                        }
                        Toggle("Same years of service", isOn: $holdYOS)
                            .font(.subheadline)
                        Text(holdYOS
                             ? "Shows the effect of the pay raise alone at \(store.profile.yos()) YOS."
                             : "Uses your YOS in each year (set a PEBD in Profile) — raise + longevity.")
                            .font(.caption).foregroundStyle(.secondary)
                    }

                    if let a, let b {
                        deltaCard(a, b)
                        annualCard(a, b)
                    } else {
                        ContentUnavailableView("Not on the pay table", systemImage: "tablecells",
                                               description: Text("Your grade has no rate at this many years of service in one of these years."))
                    }

                    basicByYearChart
                    payCurveChart
                    raiseByGradeChart(from: from, to: to)
                }
                .padding()
            }
            .navigationTitle("Compare Years")
        }
    }

    private func yearMenu(_ title: String, selection: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Picker(title, selection: selection) {
                ForEach(store.years) { Text($0.label).tag($0.year) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ label: String, _ x: Double, _ y: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(x.usd) → \(y.usd)")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            DeltaText(delta: y - x, percent: x > 0 ? (y - x) / x : nil)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func deltaCard(_ a: PayBreakdown, _ b: PayBreakdown) -> some View {
        Card(title: "Monthly") {
            row("Basic pay", a.basic, b.basic)
            Divider()
            row("BAS", a.bas, b.bas)
            Divider()
            if a.bah > 0 || b.bah > 0 {
                row("BAH", a.bah, b.bah)
                Divider()
            }
            row("Gross pay", a.gross, b.gross)
            Divider()
            row("Est. taxes", a.taxes, b.taxes)
            Divider()
            row("Take-home", a.net, b.net)
            if !holdYOS {
                Text("YOS: \(a.yos) → \(b.yos)").font(.caption).foregroundStyle(.secondary)
            }
            Text(store.profile.bahAuto ? "BAH uses each year's rate for your ZIP (2027 uses 2026). Special pays held constant." : "BAH and special pays are held at your Profile amounts.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func annualCard(_ a: PayBreakdown, _ b: PayBreakdown) -> some View {
        Card(title: "Per year") {
            HStack(alignment: .top) {
                stat("Gross", b.gross * 12, delta: (b.gross - a.gross) * 12)
                Spacer()
                stat("Take-home", b.net * 12, delta: (b.net - a.net) * 12)
            }
        }
    }

    private func stat(_ title: String, _ value: Double, delta: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value.usd0).font(.title2.bold()).monospacedDigit()
            Text(delta.signedUSD0 + " / yr")
                .font(.caption.weight(.semibold))
                .foregroundStyle(delta >= 0 ? Color.green : Color.red)
        }
    }

    // MARK: Charts

    private struct YearPoint: Identifiable { let id = UUID(); let label: String; let value: Double; let projected: Bool }

    private var basicByYearChart: some View {
        let yos = store.profile.yos()
        let points: [YearPoint] = store.years.compactMap { y in
            y.basicPay(store.profile.grade, yos: yos, e1UnderFour: store.profile.e1UnderFourMonths)
                .map { YearPoint(label: y.shortLabel, value: $0, projected: y.isProjected) }
        }
        return Card(title: "Basic pay by year — \(store.profile.grade.rawValue), \(yos) YOS") {
            Chart(points) { p in
                BarMark(x: .value("Year", p.label), y: .value("Monthly", p.value))
                    .foregroundStyle(p.projected ? Color.brandLight.opacity(0.45) : Color.brand)
                    .cornerRadius(6)
                    .annotation(position: .top) {
                        Text(p.value.usd0).font(.caption2.weight(.semibold)).monospacedDigit()
                    }
            }
            .chartYAxis { AxisMarks(format: .currency(code: "USD").precision(.fractionLength(0))) }
            .frame(height: 200)
            Text("* projected").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private struct CurvePoint: Identifiable { let id = UUID(); let year: String; let yos: Int; let value: Double }

    private var payCurveChart: some View {
        let grade = store.profile.grade
        var pts: [CurvePoint] = []
        for y in store.years {
            for (i, t) in PayData.yosThresholds.enumerated() {
                if let v = y.table[grade.rawValue]?[i] {
                    pts.append(CurvePoint(year: y.shortLabel, yos: t, value: min(v, grade.isGeneralOfficer ? y.capGeneralOfficer : y.capOther)))
                }
            }
        }
        let current = store.profile.yos()
        return Card(title: "\(grade.rawValue) pay across a career") {
            Chart {
                ForEach(pts) { p in
                    LineMark(x: .value("YOS", p.yos), y: .value("Monthly", p.value))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(by: .value("Year", p.year))
                }
                RuleMark(x: .value("You", current))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("You").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .chartXAxisLabel("Years of service")
            .chartYAxis { AxisMarks(format: .currency(code: "USD").precision(.fractionLength(0))) }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 230)
        }
    }

    private struct GradeRaise: Identifiable { let id = UUID(); let grade: String; let pct: Double }

    private func raiseByGradeChart(from: Int, to: Int) -> some View {
        let ya = store.year(from), yb = store.year(to)
        let yos = store.profile.yos()
        let order: [Grade] = [.e1, .e2, .e3, .e4, .e5, .e6, .e7, .e8, .e9, .w1, .w2, .w3, .w4, .w5, .o1, .o2, .o3, .o4, .o5, .o6, .o7, .o8, .o9, .o10]
        let data: [GradeRaise] = order.compactMap { g in
            let col = PayYear.columnIndex(forYOS: yos)
            // Fall back to the first YOS column the grade appears in.
            let idx = (ya.table[g.rawValue]?[col] != nil) ? col : (ya.table[g.rawValue]?.firstIndex { $0 != nil } ?? col)
            let t = PayData.yosThresholds[idx]
            guard let x = ya.basicPay(g, yos: t), let y = yb.basicPay(g, yos: t), x > 0 else { return nil }
            return GradeRaise(grade: g.rawValue, pct: (y - x) / x)
        }
        return Card(title: "Raise by grade, \(from) → \(to)") {
            Chart(data) { d in
                BarMark(x: .value("Grade", d.grade), y: .value("Raise", d.pct))
                    .foregroundStyle(d.grade == store.profile.grade.rawValue ? Color.orange : Color.brandLight)
            }
            .chartYAxis { AxisMarks(format: FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0))) }
            .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.system(size: 7)) } }
            .frame(height: 180)
            Text("At \(yos) YOS (or the grade's first column). Caps on senior officer pay can flatten raises.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}
