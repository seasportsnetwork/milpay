import SwiftUI
import Charts

/// Pay charts: any two years side by side, by category and years of service.
struct TablesView: View {
    @Environment(AppStore.self) private var store
    @State private var yearA = 2025
    @State private var yearB = 2026
    @State private var category: GradeCategory = .officer
    @State private var yos = 12
    @State private var didInit = false

    var body: some View {
        let a = store.year(yearA), b = store.year(yearB)
        let grades = Array(Grade.allCases.filter { $0.category == category }.reversed())

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero(a, b)
                    TabStrip(items: [(GradeCategory.enlisted, "Enlisted"), (.warrant, "Warrant"), (.officer, "Officer"), (.priorEnlisted, "Prior Enl.")],
                             selection: $category)
                    Card {
                        HStack {
                            Text("Grade").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(a.shortLabel).font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 78, alignment: .trailing)
                            Text(b.shortLabel).font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 78, alignment: .trailing)
                            Color.clear.frame(width: 8)
                        }
                        ForEach(grades) { g in
                            NavigationLink {
                                GradeDetailView(grade: g, a: a, b: b, branch: store.profile.branch, highlightYOS: yos)
                            } label: {
                                gradeRow(g, a, b)
                            }
                            .buttonStyle(.plain)
                            if g != grades.last { Divider() }
                        }
                    }
                    Text("Tap a grade to see every years-of-service step.")
                        .font(.caption2).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
                .animation(.snappy, value: yearA)
                .animation(.snappy, value: yearB)
                .animation(.snappy, value: yos)
                .animation(.snappy, value: category)
            }
            .navigationTitle("Pay Charts")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                guard !didInit else { return }
                didInit = true
                category = store.profile.grade.category
                let t = PayData.yosThresholds[PayYear.columnIndex(forYOS: store.profile.yos())]
                yos = t
                yearB = store.profile.payYear
                yearA = store.years.map(\.year).filter { $0 < yearB }.max() ?? store.years.first?.year ?? 2025
            }
        }
    }

    // MARK: Hero

    private func hero(_ a: PayYear, _ b: PayYear) -> some View {
        let g = store.profile.grade
        let va = a.basicPay(g, yos: yos), vb = b.basicPay(g, yos: yos)
        return HeroCard {
            Text("COMPARE ANY TWO YEARS").font(.caption.weight(.bold)).opacity(0.8)
            HStack(spacing: 10) {
                yearMenu($yearA, label: "Year A")
                Image(systemName: "arrow.right").font(.headline).opacity(0.7)
                yearMenu($yearB, label: "Year B")
            }
            HStack(spacing: 10) {
                Menu {
                    Picker("Years of service", selection: $yos) {
                        ForEach(PayData.yosThresholds, id: \.self) { t in
                            Text(t == 0 ? "Under 2 years" : "Over \(t) years").tag(t)
                        }
                    }
                } label: {
                    HStack {
                        Image(systemName: "calendar")
                        Text(yosLabel).font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(.white.opacity(0.15), in: Capsule())
                    .foregroundStyle(.white)
                }
                Spacer()
            }
            if let va, let vb {
                Divider().overlay(.white.opacity(0.3))
                Text("Your grade (\(g.rawValue)), \(yosLabel.lowercased())").font(.subheadline).opacity(0.8)
                HStack(alignment: .firstTextBaseline) {
                    Text(vb.usd).font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText(value: vb))
                    Spacer()
                    Text((vb - va).signedUSD).font(.headline).monospacedDigit()
                        .foregroundStyle(vb >= va ? Color.positive : Color.negative)
                }
                Text("vs \(va.usd) in \(a.shortLabel) · \(va > 0 ? ((vb - va) / va).signedPct : "—")")
                    .font(.caption).opacity(0.8)
            }
        }
    }

    private var yosLabel: String { yos == 0 ? "Under 2 years" : "Over \(yos) years" }

    private func yearMenu(_ binding: Binding<Int>, label: String) -> some View {
        Menu {
            Picker(label, selection: binding) {
                ForEach(store.years) { Text($0.label).tag($0.year) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(label.uppercased()).font(.system(size: 9, weight: .bold)).opacity(0.75)
                HStack(spacing: 4) {
                    Text(store.year(binding.wrappedValue).shortLabel).font(.title2.weight(.bold))
                    Image(systemName: "chevron.up.chevron.down").font(.caption2).opacity(0.8)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    // MARK: Rows

    private func gradeRow(_ g: Grade, _ a: PayYear, _ b: PayYear) -> some View {
        let va = a.basicPay(g, yos: yos), vb = b.basicPay(g, yos: yos)
        let mine = g == store.profile.grade
        return HStack {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(g.rawValue).font(.headline)
                    if mine {
                        Text("YOU").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Color.brandLight, in: Capsule())
                    }
                }
                Text(store.profile.branch.title(g)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(va?.usd0 ?? "—").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 78, alignment: .trailing)
            VStack(alignment: .trailing, spacing: 1) {
                Text(vb?.usd0 ?? "—").font(.subheadline.weight(.semibold)).monospacedDigit()
                if let va, let vb, va > 0 {
                    Text(((vb - va) / va).signedPct).font(.caption2.weight(.bold))
                        .foregroundStyle(vb >= va ? Color.positive : Color.negative)
                }
            }
            .frame(width: 78, alignment: .trailing)
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary).frame(width: 8)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

struct GradeDetailView: View {
    let grade: Grade
    let a: PayYear
    let b: PayYear
    let branch: Branch
    let highlightYOS: Int

    private struct Pt: Identifiable { let id = UUID(); let yos: Int; let value: Double; let year: String }

    var body: some View {
        let cols = PayData.yosThresholds.filter { b.basicPay(grade, yos: $0) != nil || a.basicPay(grade, yos: $0) != nil }
        let la = a.shortLabel
        let lb = b.shortLabel == a.shortLabel ? b.shortLabel + " (B)" : b.shortLabel
        let pts: [Pt] = cols.flatMap { t -> [Pt] in
            var r: [Pt] = []
            if let v = a.basicPay(grade, yos: t) { r.append(Pt(yos: t, value: v, year: la)) }
            if let v = b.basicPay(grade, yos: t) { r.append(Pt(yos: t, value: v, year: lb)) }
            return r
        }

        ScrollView {
            VStack(spacing: 16) {
                Card(title: "\(grade.rawValue) · \(branch.title(grade))") {
                    Chart(pts) { p in
                        LineMark(x: .value("YOS", p.yos), y: .value("Pay", p.value))
                            .foregroundStyle(by: .value("Year", p.year))
                            .interpolationMethod(.stepEnd)
                    }
                    .chartForegroundStyleScale([la: Color.brandLight.opacity(0.45), lb: Color.brandLight])
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { if let d = v.as(Double.self) { Text(d.compactUSD) } } } }
                    .chartXAxisLabel("Years of service")
                    .chartLegend(position: .top, alignment: .leading)
                    .frame(height: 190)
                }
                Card {
                    HStack {
                        Text("Service").font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                        Text(la).font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 80, alignment: .trailing)
                        Text(lb).font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 80, alignment: .trailing)
                        Text("Change").font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 62, alignment: .trailing)
                    }
                    ForEach(cols, id: \.self) { t in
                        detailRow(t)
                    }
                }
                Text(grade.isGeneralOfficer
                     ? "Limited to Executive Schedule Level II (\(b.capGeneralOfficer.usd)/mo)."
                     : "Basic pay for O-6 and below is limited to Executive Schedule Level V (\(b.capOther.usd)/mo).")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle(grade.rawValue)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detailRow(_ t: Int) -> some View {
        let va = a.basicPay(grade, yos: t), vb = b.basicPay(grade, yos: t)
        let hl = PayYear.columnIndex(forYOS: highlightYOS) == PayYear.columnIndex(forYOS: t)
        var change = "—"
        var up = true
        if let va, let vb { change = (vb - va).signedUSD0; up = vb >= va }
        return HStack {
            Text(t == 0 ? "Under 2" : "Over \(t)").font(.subheadline.weight(hl ? .bold : .regular))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(va?.usd0 ?? "—").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                .frame(width: 80, alignment: .trailing)
            Text(vb?.usd0 ?? "—").font(.subheadline.weight(.semibold)).monospacedDigit()
                .frame(width: 80, alignment: .trailing)
            Text(change).font(.caption.weight(.bold)).monospacedDigit()
                .foregroundStyle(up ? Color.positive : Color.negative)
                .frame(width: 62, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .padding(.horizontal, hl ? 6 : 0)
        .background(hl ? Color.brandLight.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
    }
}
