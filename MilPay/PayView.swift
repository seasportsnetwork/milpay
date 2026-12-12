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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let b {
                        ShareLink(item: shareImage(b, year: year),
                                  subject: Text("My \(year.label) military pay"),
                                  message: Text(shareText(b, year: year)),
                                  preview: SharePreview("Pay breakdown", image: shareImage(b, year: year)))
                    }
                }
            }
        }
    }

    // MARK: Sharing

    @MainActor
    private func shareImage(_ b: PayBreakdown, year: PayYear) -> Image {
        let r = ImageRenderer(content: ShareCard(b: b, year: year, profile: store.profile).frame(width: 390))
        r.scale = 3
        return r.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "dollarsign.circle")
    }

    private func shareText(_ b: PayBreakdown, year: PayYear) -> String {
        var lines = ["\(store.profile.branch.rawValue) \(store.profile.grade.rawValue), \(b.yos) YOS — \(year.label)",
                     "Basic pay: \(b.basic.usd)", "BAS: \(b.bas.usd)"]
        if b.bah > 0 { lines.append("BAH: \(b.bah.usd)") }
        lines += ["Gross: \(b.gross.usd)/mo (\((b.gross * 12).usd0)/yr)", "Est. take-home: \(b.net.usd)/mo"]
        return lines.joined(separator: "\n")
    }

    private var bahDetail: String {
        let p = store.profile
        guard p.bahAuto, let db = BAHDatabase.shared, let m = p.mhaIndex else { return "Tax-free" }
        return "Tax-free • \(db.name(m)) • \(p.hasDependents ? "w/" : "w/o") deps"
    }

    // MARK: Sections

    private func hero(_ b: PayBreakdown, year: PayYear) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("\(store.profile.grade.rawValue) • \(b.yos) YOS", systemImage: store.profile.branch.symbol)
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
            if b.bah > 0 { AmountRow(label: "BAH", amount: b.bah, detail: bahDetail) }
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

struct ShareCard: View {
    let b: PayBreakdown
    let year: PayYear
    let profile: Profile

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(profile.branch.rawValue, systemImage: profile.branch.symbol).font(.headline)
                Spacer()
                Text(year.label).font(.subheadline.weight(.semibold))
            }
            Text("\(profile.grade.rawValue) · \(profile.branch.title(profile.grade)) · \(b.yos) YOS")
                .font(.subheadline).opacity(0.85)
            VStack(alignment: .leading, spacing: 2) {
                Text("Monthly gross").font(.caption).opacity(0.8)
                Text(b.gross.usd).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                Text("\((b.gross * 12).usd0) per year · \(b.taxFree.usd0)/mo tax-free").font(.caption).opacity(0.85)
            }
            Divider().overlay(.white.opacity(0.4))
            row("Basic pay", b.basic)
            row("BAS", b.bas)
            if b.bah > 0 { row("BAH", b.bah) }
            if b.specialTaxable + b.specialTaxFree > 0 { row("Special pays", b.specialTaxable + b.specialTaxFree) }
            row("Est. take-home", b.net, bold: true)
            Text("MilPay · estimates only").font(.caption2).opacity(0.7)
        }
        .foregroundStyle(.white)
        .padding(24)
        .background(LinearGradient(colors: [.brand, .brandLight], startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private func row(_ label: String, _ v: Double, bold: Bool = false) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(v.usd).monospacedDigit()
        }
        .font(bold ? .headline : .subheadline)
    }
}
