import SwiftUI

struct ProfileView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            Form {
                Section {
                    Toggle("Use Pay Entry Base Date", isOn: $store.profile.usePEBD)
                    if store.profile.usePEBD {
                        DatePicker("PEBD", selection: $store.profile.pebd, in: ...Date.now, displayedComponents: .date)
                        LabeledContent("Years of service", value: "\(store.profile.yos())")
                    }
                    if store.profile.grade == .e1 {
                        Toggle("E-1 under 4 months", isOn: $store.profile.e1UnderFourMonths)
                    }
                } header: {
                    Text("Service")
                } footer: {
                    Text("With a PEBD, years of service update automatically and the planner shows your next longevity raise.")
                }

                Section {
                    ForEach($store.profile.otherDeductions) { $item in
                        NavigationLink {
                            LineItemEditor(item: $item, showsTaxable: false)
                        } label: {
                            lineLabel(item)
                        }
                    }
                    .onDelete { store.profile.otherDeductions.remove(atOffsets: $0) }
                    Button {
                        store.profile.otherDeductions.append(LineItem(name: "Allotment", amount: 0, taxable: false))
                    } label: {
                        Label("Add deduction or allotment", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("Other deductions & allotments")
                } footer: {
                    Text("TSP, SGLI and taxes are set in the calculator's Taxes section.")
                }

                Section {
                    percentStepper("E-1–O-3, Warrant", value: $store.profile.projectedJuniorRaisePct, range: 0...15, step: 0.1)
                    percentStepper("O-4 and above", value: $store.profile.projectedSeniorRaisePct, range: 0...15, step: 0.1)
                    Button("Reset to NDAA ceiling (6% / 5%)") {
                        store.profile.projectedJuniorRaisePct = 6
                        store.profile.projectedSeniorRaisePct = 5
                    }
                } header: {
                    Text("2027 projection")
                } footer: {
                    Text("The FY27 NDAA lets the President set 2027 raises of up to 6% (enlisted, warrant, O-1–O-3) and 5% (O-4+). Update these once the final rate is announced.")
                }

                Section("App") {
                    Picker("Appearance", selection: $store.profile.appearance) {
                        ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
                    }
                    NavigationLink("Data sources & notes") { AboutView() }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func lineLabel(_ item: LineItem) -> some View {
        HStack {
            Text(item.name)
            Spacer()
            Text(item.amount.usd).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func currencyField(_ title: String, value: Binding<Double>) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .currency(code: "USD"))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        }
    }

    private func percentStepper(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        Stepper(value: value, in: range, step: step) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue.formatted(.number.precision(.fractionLength(0...2))))%")
                    .monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}

struct LineItemEditor: View {
    @Binding var item: LineItem
    var showsTaxable: Bool

    var body: some View {
        Form {
            TextField("Name", text: $item.name)
            LabeledContent("Monthly amount") {
                TextField("Amount", value: $item.amount, format: .currency(code: "USD"))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
            if showsTaxable {
                Toggle("Taxable", isOn: $item.taxable)
            }
        }
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SpecialPayPreset {
    let name: String
    let amount: Double
    let taxable: Bool

    static let all: [SpecialPayPreset] = [
        .init(name: "Aviation Incentive Pay", amount: 1_000, taxable: true),
        .init(name: "Hazardous Duty Incentive Pay", amount: 150, taxable: true),
        .init(name: "Imminent Danger Pay", amount: 225, taxable: true),
        .init(name: "Family Separation Allowance", amount: 250, taxable: false),
        .init(name: "Hardship Duty Pay (Location)", amount: 100, taxable: true),
        .init(name: "Special Duty Assignment Pay", amount: 150, taxable: true),
        .init(name: "Foreign Language Proficiency", amount: 200, taxable: true),
        .init(name: "OHA / OCONUS COLA", amount: 0, taxable: false),
        .init(name: "CONUS COLA", amount: 0, taxable: true),
    ]
}

struct AboutView: View {
    var body: some View {
        List {
            Section("Pay tables") {
                Text("2025 basic pay: DFAS active-duty table effective 1 Apr 2025 (4.5% raise in January plus the junior-enlisted pay table increase in April).")
                Text("2026 basic pay: DFAS active-duty table effective 1 Jan 2026 (3.8% raise).")
                Text("Basic pay is shown as actually paid: O-7 to O-10 are capped at Executive Schedule Level II and O-6 and below at Level V.")
                Text("2027 is a projection from 2026 using the percentages you set in Profile.")
            }
            Section("Allowances") {
                Text("BAS 2025: $465.77 enlisted / $320.78 officer.")
                Text("BAS 2026: $476.95 enlisted / $328.48 officer.")
                Text("BAH 2023–2026: DTMO BAH ASCII tables for all housing areas, with the DTMO ZIP-to-MHA file. 2027 uses 2026 rates until DTMO publishes.")
            }
            Section("Taxes") {
                Text("Federal withholding follows IRS Publication 15-T (percentage method) for each year — 2025, 2026 and 2027 tables — using your Form W-4 entries (2020+ or pre-2020 allowances). This is the method DFAS uses.")
                Text("Social Security 6.2% up to the wage base; Medicare 1.45% (+0.9% over $200,000). BAS, BAH and tax-free special pays are excluded.")
                Text("State tax: 2026 brackets, standard deductions, exemptions and credits (Tax Foundation) with each state's treatment of resident active-duty pay (Air Force benefits fact sheet). It's an annual liability estimate; DFAS state withholding can differ, and income phase-outs in some states are simplified. 'Head of household' uses single state brackets.")
            }
            Section("Privacy") {
                Text("No ads, no accounts, no tracking. Everything stays on this device.")
            }
            Section {
                Text("Estimates only — your LES is the authority.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("About")
    }
}
