import SwiftUI

struct ProfileView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            Form {
                Section("Service") {
                    Picker("Pay grade", selection: $store.profile.grade) {
                        ForEach(GradeCategory.allCases) { cat in
                            Section(cat.rawValue) {
                                ForEach(Grade.allCases.filter { $0.category == cat }) { g in
                                    Text("\(g.rawValue) · \(g.title)").tag(g)
                                }
                            }
                        }
                    }
                    .pickerStyle(.navigationLink)
                    Toggle("Use Pay Entry Base Date", isOn: $store.profile.usePEBD)
                    if store.profile.usePEBD {
                        DatePicker("PEBD", selection: $store.profile.pebd, in: ...Date.now, displayedComponents: .date)
                        LabeledContent("Years of service", value: "\(store.profile.yos())")
                    } else {
                        Stepper("Years of service: \(store.profile.yearsOfService)",
                                value: $store.profile.yearsOfService, in: 0...40)
                    }
                    if store.profile.grade == .e1 {
                        Toggle("Under 4 months of service", isOn: $store.profile.e1UnderFourMonths)
                    }
                }

                Section {
                    currencyField("BAH (monthly)", value: $store.profile.bahMonthly)
                    Toggle("Receives BAS", isOn: $store.profile.receivesBAS)
                    Link(destination: URL(string: "https://www.travel.dod.mil/Allowances/Basic-Allowance-for-Housing/BAH-Rate-Lookup/")!) {
                        Label("Look up BAH by ZIP (DTMO)", systemImage: "safari")
                    }
                } header: {
                    Text("Allowances")
                } footer: {
                    Text("Enter BAH from your LES or the DTMO calculator — it depends on ZIP, grade and dependents.")
                }

                Section {
                    ForEach($store.profile.specialPays) { $item in
                        NavigationLink {
                            LineItemEditor(item: $item, showsTaxable: true)
                        } label: {
                            lineLabel(item)
                        }
                    }
                    .onDelete { store.profile.specialPays.remove(atOffsets: $0) }
                    Menu {
                        ForEach(SpecialPayPreset.all, id: \.name) { preset in
                            Button(preset.name) {
                                store.profile.specialPays.append(LineItem(name: preset.name, amount: preset.amount, taxable: preset.taxable))
                            }
                        }
                        Divider()
                        Button("Custom…") {
                            store.profile.specialPays.append(LineItem(name: "Special pay", amount: 0))
                        }
                    } label: {
                        Label("Add special or incentive pay", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("Special & incentive pays")
                } footer: {
                    Text("Preset amounts are common rates — check your LES and edit as needed.")
                }

                Section("Taxes") {
                    Picker("Filing status", selection: $store.profile.filingStatus) {
                        ForEach(FilingStatus.allCases) { Text($0.rawValue).tag($0) }
                    }
                    percentStepper("State income tax", value: $store.profile.stateTaxPct, range: 0...13, step: 0.25)
                }

                Section {
                    percentStepper("TSP Traditional", value: $store.profile.tspTraditionalPct, range: 0...100, step: 1)
                    percentStepper("TSP Roth", value: $store.profile.tspRothPct, range: 0...100, step: 1)
                    currencyField("SGLI (monthly)", value: $store.profile.sgliMonthly)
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
                    Text("Deductions")
                } footer: {
                    Text("TSP is a percent of basic pay and is held to the IRS elective limit. SGLI at $500,000 coverage is about $26/mo including TSGLI.")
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

                Section("About") {
                    NavigationLink("Data sources & notes") { AboutView() }
                }
            }
            .navigationTitle("Profile")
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
                Text("BAH varies by ZIP, grade and dependency status; enter it from your LES or DTMO.")
            }
            Section("Taxes") {
                Text("Federal tax is an annualized estimate using IRS brackets and the standard deduction for each year (2027 uses 2026 values). Actual withholding depends on your W-4 and can differ.")
                Text("Social Security 6.2% up to the wage base; Medicare 1.45%. BAS, BAH and tax-free special pays are excluded.")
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
