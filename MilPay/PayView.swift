import SwiftUI
import Charts

struct PayView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        @Bindable var store = store
        let year = store.year(store.profile.payYear)
        let yos = store.profile.yos(on: .now)
        let b = PayCalculator.compute(profile: store.profile, year: year, yos: yos)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    YearPicker(years: store.years, selection: $store.profile.payYear)

                    if let b {
                        hero(b, year: year)
                        nextStep(year: year)
                        breakdownChart(b)
                        entitlements(b)
                        deductions(b)
                        annual(b)
                    } else {
                        ContentUnavailableView(
                            "No rate at \(yos) YOS",
                            systemImage: "questionmark.circle",
                            description: Text("\(store.profile.grade.rawValue) starts at over \(year.minimumYOS(for: store.profile.grade)) years of service on the pay table. Adjust your grade or years in Profile."))
                    }

                    Text(year.effectiveNote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
            }
            .navigationTitle("My Pay")
        }
    }

    // MARK: Sections

    private func hero(_ b: PayBreakdown, year: PayYear) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(store.profile.grade.rawValue) • \(b.yos) YOS")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.white.opacity(0.18), in: Capsule())
                Spacer()
                if year.isProjected {
                    Label("Projected", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                }
            }
            Text("Estimated take-home / month")
                .font(.subheadline).opacity(0.85)
            Text(b.net.usd)
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
            HStack(spacing: 18) {
                VStack(alignment: .leading) {
                    Text("Per paycheck").font(.caption).opacity(0.8)
                    Text(b.perPaycheck.usd).font(.headline).monospacedDigit()
                }
                VStack(alignment: .leading) {
                    Text("Gross").font(.caption).opacity(0.8)
                    Text(b.gross.usd).font(.headline).monospacedDigit()
                }
                VStack(alignment: .leading) {
                    Text("Tax-free").font(.caption).opacity(0.8)
                    Text(b.taxFree.usd).font(.headline).monospacedDigit()
                }
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [.brand, .brandLight], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @ViewBuilder
    private func nextStep(year: PayYear) -> some View {
        if let step = store.profile.nextLongevityStep(),
           let now = year.basicPay(store.profile.grade, yos: store.profile.yos()),
           let then = year.basicPay(store.profile.grade, yos: step.yos) {
            Card {
                HStack(spacing: 12) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.title2).foregroundStyle(Color.brandLight)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Next longevity raise: over \(step.yos)")
                            .font(.subheadline.weight(.semibold))
                        Text(step.date.formatted(date: .long, time: .omitted))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    DeltaText(delta: then - now, percent: nil)
                }
            }
        }
    }

    private struct Slice: Identifiable {
        let id = UUID(); let name: String; let value: Double; let color: Color
    }

    private func breakdownChart(_ b: PayBreakdown) -> some View {
        let slices = [
            Slice(name: "Take-home", value: b.net, color: .green),
            Slice(name: "Taxes", value: b.taxes, color: .red),
            Slice(name: "TSP", value: b.tspTraditional + b.tspRoth, color: .blue),
            Slice(name: "SGLI & other", value: b.sgli + b.other, color: .orange),
        ].filter { $0.value > 0 }

        return Card(title: "Where it goes") {
            HStack(spacing: 16) {
                Chart(slices) { s in
                    SectorMark(angle: .value("Amount", s.value), innerRadius: .ratio(0.62), angularInset: 1.5)
                        .cornerRadius(4)
                        .foregroundStyle(s.color)
                }
                .frame(width: 130, height: 130)
                .chartBackground { _ in
                    VStack(spacing: 0) {
                        Text((b.net / max(b.gross, 1)).formatted(.percent.precision(.fractionLength(0))))
                            .font(.title3.bold())
                        Text("kept").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(slices) { s in
                        HStack {
                            Circle().fill(s.color).frame(width: 9, height: 9)
                            Text(s.name).font(.subheadline)
                            Spacer()
                            Text(s.value.usd0).font(.subheadline).monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    private func entitlements(_ b: PayBreakdown) -> some View {
        Card(title: "Entitlements") {
            AmountRow(label: "Basic pay", amount: b.basic, detail: "Taxable")
            if b.bas > 0 { AmountRow(label: "BAS", amount: b.bas, detail: "Tax-free") }
            if b.bah > 0 { AmountRow(label: "BAH", amount: b.bah, detail: "Tax-free") }
            ForEach(store.profile.specialPays) { item in
                AmountRow(label: item.name, amount: item.amount, detail: item.taxable ? "Taxable" : "Tax-free")
            }
            Divider()
            AmountRow(label: "Gross", amount: b.gross, bold: true)
        }
    }

    private func deductions(_ b: PayBreakdown) -> some View {
        Card(title: "Deductions (estimated)") {
            AmountRow(label: "Federal income tax", amount: b.federal, detail: "\(store.profile.filingStatus.rawValue), \(b.marginalRate.formatted(.percent)) bracket", negative: true)
            AmountRow(label: "Social Security", amount: b.socialSecurity, negative: true)
            AmountRow(label: "Medicare", amount: b.medicare, negative: true)
            if b.state > 0 { AmountRow(label: "State tax", amount: b.state, negative: true) }
            if b.tspTraditional > 0 { AmountRow(label: "TSP Traditional", amount: b.tspTraditional, detail: "\(store.profile.tspTraditionalPct.formatted())% of basic", negative: true) }
            if b.tspRoth > 0 { AmountRow(label: "TSP Roth", amount: b.tspRoth, detail: "\(store.profile.tspRothPct.formatted())% of basic", negative: true) }
            if b.sgli > 0 { AmountRow(label: "SGLI", amount: b.sgli, negative: true) }
            ForEach(store.profile.otherDeductions) { item in
                AmountRow(label: item.name, amount: item.amount, negative: true)
            }
            Divider()
            AmountRow(label: "Total deductions", amount: b.deductions, negative: true, bold: true)
        }
    }

    private func annual(_ b: PayBreakdown) -> some View {
        Card(title: "Annual") {
            AmountRow(label: "Gross pay", amount: b.gross * 12)
            AmountRow(label: "Take-home", amount: b.net * 12)
            AmountRow(label: "Tax-free allowances", amount: b.taxFree * 12)
            AmountRow(label: "TSP contributions", amount: (b.tspTraditional + b.tspRoth) * 12)
            Divider()
            AmountRow(label: "Civilian salary equivalent", amount: b.civilianEquivalentAnnual,
                      detail: "Taxable salary that matches this package after taxes", bold: true)
        }
    }
}
