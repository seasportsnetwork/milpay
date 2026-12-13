import SwiftUI
import UniformTypeIdentifiers

// MARK: - Overseas COLA data (bundled)

final class OverseasCOLA {
    struct Location: Identifiable, Hashable {
        let country: String
        let locality: String
        let code: String
        let index: Double
        let effective: String
        var id: String { code + locality }
        var title: String { "\(locality), \(country)" }
    }

    static let shared = OverseasCOLA()
    private(set) var locations: [Location] = []
    private var spendable: [(min: Double, max: Double, byDeps: [Double])] = []

    private init() {
        guard let url = Bundle.main.url(forResource: "cola", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let rows = obj["spendable"] as? [[Any]] {
            spendable = rows.compactMap { r in
                guard r.count == 3, let lo = (r[0] as? NSNumber)?.doubleValue, let hi = (r[1] as? NSNumber)?.doubleValue,
                      let s = r[2] as? [NSNumber] else { return nil }
                return (lo, hi, s.map(\.doubleValue))
            }
        }
        if let rows = obj["locations"] as? [[Any]] {
            locations = rows.compactMap { r in
                guard r.count == 5, let c = r[0] as? String, let l = r[1] as? String, let code = r[2] as? String,
                      let idx = (r[3] as? NSNumber)?.doubleValue, let eff = r[4] as? String else { return nil }
                return Location(country: c, locality: l, code: code, index: idx, effective: eff)
            }
        }
    }

    var countries: [String] { Array(Set(locations.map(\.country))).sorted() }

    /// Monthly overseas COLA estimate: spendable income (by annual pay and dependents) × (index − 100)% ÷ 12.
    func monthlyCOLA(index: Double, annualPay: Double, dependents: Int) -> Double {
        guard index > 100,
              let row = spendable.first(where: { annualPay >= $0.min && annualPay <= $0.max }) ?? spendable.last,
              !row.byDeps.isEmpty else { return 0 }
        let s = row.byDeps[min(max(dependents, 0), row.byDeps.count - 1)]
        return (s * (index - 100) / 100 / 12 * 100).rounded() / 100
    }
}

/// Searchable list of overseas COLA locations.
struct OverseasPicker: View {
    @Binding var selection: OverseasCOLA.Location?
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let all = OverseasCOLA.shared.locations
        let q = query.lowercased()
        let filtered = q.isEmpty ? all : all.filter { $0.locality.lowercased().contains(q) || $0.country.lowercased().contains(q) }
        let groups = Dictionary(grouping: filtered, by: \.country).sorted { $0.key < $1.key }

        NavigationStack {
            List {
                if selection != nil {
                    Section {
                        Button(role: .destructive) { selection = nil; dismiss() } label: {
                            Label("Clear overseas station", systemImage: "xmark.circle.fill")
                        }
                    }
                }
                ForEach(groups, id: \.key) { country, locs in
                    Section(country) {
                        ForEach(locs) { loc in
                            Button {
                                selection = loc
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(loc.locality).font(.body.weight(.semibold)).foregroundStyle(.primary)
                                        Text("COLA index \(Int(loc.index)) · \(loc.code)").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if loc == selection { Image(systemName: "checkmark").foregroundStyle(Color.brandLight) }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ramstein, Okinawa, Korea…")
            .navigationTitle("Overseas station")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

// MARK: - Responsive buttons

/// Instant press feedback so taps never feel ignored.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Lazy share image

/// Renders the share card only when the user actually shares (not on every screen update).
struct PayShareItem: Transferable {
    let b: PayBreakdown
    let year: PayYear
    let profile: Profile

    @MainActor func render() -> Data? {
        let r = ImageRenderer(content: ShareCard(b: b, year: year, profile: profile).frame(width: 390))
        r.scale = 3
        return r.uiImage?.pngData()
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            await MainActor.run { item.render() } ?? Data()
        }
    }
}

// MARK: - Approximate OHA ceilings (bundled)

final class OverseasOHA {
    static let shared = OverseasOHA()
    private var byCode: [String: (name: String, rates: [String: (rent: Double, util: Double)])] = [:]
    private var woRent = 0.9, woUtil = 0.75

    private init() {
        guard let url = Bundle.main.url(forResource: "oha", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let wo = obj["woDeps"] as? [String: NSNumber] {
            woRent = wo["rent"]?.doubleValue ?? 0.9
            woUtil = wo["util"]?.doubleValue ?? 0.75
        }
        for (code, v) in (obj["byCOLACode"] as? [String: [String: Any]]) ?? [:] {
            guard let name = v["name"] as? String, let r = v["rates"] as? [String: [NSNumber]] else { continue }
            var rates: [String: (Double, Double)] = [:]
            for (g, pair) in r where pair.count == 2 { rates[g] = (pair[0].doubleValue, pair[1].doubleValue) }
            byCode[code] = (name, rates)
        }
    }

    private func key(for g: Grade) -> String {
        switch g {
        case .o1e: return "O1"
        case .o2e: return "O2"
        case .o3e: return "O3"
        case .o7, .o8, .o9, .o10: return "O6"
        default: return g.rawValue.replacingOccurrences(of: "-", with: "")
        }
    }

    /// Approximate monthly OHA (rent ceiling + utility allowance) for a COLA location code, or nil if not covered.
    func monthly(code: String, grade: Grade, dependents: Bool) -> (rent: Double, util: Double)? {
        guard let loc = byCode[code], let r = loc.rates[key(for: grade)] else { return nil }
        return dependents ? (r.rent, r.util) : ((r.rent * woRent).rounded(), (r.util * woUtil).rounded())
    }
}
