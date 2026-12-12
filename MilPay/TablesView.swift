import SwiftUI

struct TablesView: View {
    @Environment(AppStore.self) private var store
    @State private var year = 2026
    @State private var category: GradeCategory = .officer
    @State private var column = PayYear.columnIndex(forYOS: 12)
    @State private var showDelta = true

    var body: some View {
        let current = store.year(year)
        let prior = store.years.first { $0.year == year - 1 }
        let grades = Grade.allCases.filter { $0.category == category }.reversed()

        NavigationStack {
            List {
                Section {
                    YearPicker(years: store.years, selection: $year)
                    Picker("Category", selection: $category) {
                        ForEach(GradeCategory.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Years of service", selection: $column) {
                        ForEach(PayData.yosLabels.indices, id: \.self) { i in
                            Text(i == 0 ? "Under 2" : "Over \(PayData.yosLabels[i])").tag(i)
                        }
                    }
                    if prior != nil {
                        Toggle("Show change vs \(String(year - 1))", isOn: $showDelta)
                    }
                } footer: {
                    Text(current.effectiveNote)
                }

                Section("Monthly basic pay") {
                    ForEach(Array(grades)) { g in
                        NavigationLink {
                            GradeDetailView(grade: g, year: current, prior: prior, branch: store.profile.branch)
                        } label: {
                            gradeRow(g, current: current, prior: prior)
                        }
                    }
                }
            }
            .navigationTitle("Pay Tables")
            .onAppear {
                if store.profile.grade.category != category { category = store.profile.grade.category }
                column = PayYear.columnIndex(forYOS: store.profile.yos())
            }
        }
    }

    private func gradeRow(_ g: Grade, current: PayYear, prior: PayYear?) -> some View {
        let yos = PayData.yosThresholds[column]
        let v = current.basicPay(g, yos: yos)
        let p = prior?.basicPay(g, yos: yos)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(g.rawValue).font(.headline)
                    if g == store.profile.grade {
                        Image(systemName: "person.fill").font(.caption).foregroundStyle(Color.brandLight)
                    }
                }
                Text(store.profile.branch.title(g)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let v {
                    Text(v.usd).monospacedDigit().fontWeight(.semibold)
                    if showDelta, let p, p > 0 {
                        DeltaText(delta: v - p, percent: (v - p) / p).font(.caption)
                    }
                } else {
                    Text("—").foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct GradeDetailView: View {
    let grade: Grade
    let year: PayYear
    let prior: PayYear?
    let branch: Branch

    var body: some View {
        List {
            Section {
                ForEach(PayData.yosThresholds.indices, id: \.self) { i in
                    let yos = PayData.yosThresholds[i]
                    if let v = year.basicPay(grade, yos: yos) {
                        HStack {
                            Text(i == 0 ? "Under 2" : "Over \(PayData.yosLabels[i])")
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(v.usd).monospacedDigit().fontWeight(.semibold)
                                Text((v * 12).usd0 + " / yr").font(.caption).foregroundStyle(.secondary)
                                if let p = prior?.basicPay(grade, yos: yos), p > 0 {
                                    DeltaText(delta: v - p, percent: (v - p) / p).font(.caption)
                                }
                            }
                        }
                    }
                }
            } header: {
                Text(branch.title(grade))
            } footer: {
                Text(grade.isGeneralOfficer
                     ? "Limited to Executive Schedule Level II (\(year.capGeneralOfficer.usd)/mo)."
                     : "Basic pay for O-6 and below is limited to Executive Schedule Level V (\(year.capOther.usd)/mo).")
            }
        }
        .navigationTitle("\(grade.rawValue) — \(year.label)")
        .navigationBarTitleDisplayMode(.inline)
    }
}
