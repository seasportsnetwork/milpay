import SwiftUI

// MARK: - Shared visual language

extension Color {
    static let heroTop = Color(red: 0.07, green: 0.16, blue: 0.36)
    static let heroBottom = Color(red: 0.16, green: 0.42, blue: 0.82)
    static let positive = Color(red: 0.20, green: 0.78, blue: 0.47)
    static let negative = Color(red: 0.96, green: 0.36, blue: 0.36)
}

/// Gradient hero container used at the top of every tab.
struct HeroCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .foregroundStyle(.white)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    LinearGradient(colors: [.heroTop, .heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Circle().fill(.white.opacity(0.07)).frame(width: 220).offset(x: 140, y: -90)
                    Circle().fill(.white.opacity(0.05)).frame(width: 160).offset(x: -150, y: 110)
                }
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .shadow(color: .heroTop.opacity(0.35), radius: 16, y: 8)
    }
}

/// Small translucent stat inside a hero card.
struct HeroStat: View {
    let title: String
    let value: String
    var tint: Color = .white

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2.weight(.medium)).opacity(0.75)
            Text(value).font(.headline).monospacedDigit().foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Capsule segmented control that sits on the hero gradient.
struct HeroSegments<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                let on = item.0 == selection
                Button {
                    withAnimation(.snappy) { selection = item.0 }
                } label: {
                    Text(item.1)
                        .font(.subheadline.weight(on ? .bold : .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .foregroundStyle(on ? Color.heroTop : .white)
                        .background(on ? Color.white : Color.clear, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(.white.opacity(0.14), in: Capsule())
    }
}

/// Underlined tab strip for sections below the hero.
struct TabStrip<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                let on = item.0 == selection
                Button {
                    withAnimation(.snappy) { selection = item.0 }
                } label: {
                    VStack(spacing: 6) {
                        Text(item.1)
                            .font(.subheadline.weight(on ? .semibold : .regular))
                            .foregroundStyle(on ? Color.primary : Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        ZStack {
                            Capsule().fill(.clear).frame(height: 3)
                            if on {
                                Capsule().fill(Color.brandLight).frame(height: 3)
                                    .matchedGeometryEffect(id: "tab", in: ns)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Tappable profile chip: icon, small caption and value.
struct ChipLabel: View {
    let icon: String
    let caption: String
    let value: String
    var accent = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(accent ? .white : Color.brandLight)
                .frame(width: 26, height: 26)
                .background(accent ? Color.brandLight : Color.brandLight.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text(caption.uppercased()).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
            }
        }
        .padding(.leading, 6).padding(.trailing, 12).padding(.vertical, 6)
        .background(.background.secondary, in: Capsule())
        .overlay(Capsule().stroke(Color.primary.opacity(0.06)))
    }
}

/// Animated horizontal stacked bar with legend.
struct StackedBar: View {
    struct Segment: Identifiable { let id: String; let value: Double; let color: Color }
    let segments: [Segment]
    var height: CGFloat = 12
    var onDark = false

    var body: some View {
        let total = max(segments.reduce(0) { $0 + max(0, $1.value) }, 1)
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(segments.filter { $0.value > 0 }) { s in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(s.color)
                        .frame(width: max(3, (geo.size.width - CGFloat(segments.count) * 2) * s.value / total))
                }
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
        .background(Capsule().fill(onDark ? Color.white.opacity(0.15) : Color.secondary.opacity(0.15)))
    }
}

/// Tile with a big value and −/+ buttons — friendlier than a Stepper.
struct StepperTile: View {
    let label: String
    let value: String
    var sub: String? = nil
    let minus: () -> Void
    let plus: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(value).font(.title3.weight(.bold)).monospacedDigit()
                        .contentTransition(.numericText())
                    if let sub { Text(sub).font(.caption2).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    roundButton("minus", minus)
                    roundButton("plus", plus)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func roundButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() } } label: {
            Image(systemName: icon).font(.caption.weight(.bold))
                .frame(width: 30, height: 30)
                .background(Color.brandLight.opacity(0.15), in: Circle())
                .foregroundStyle(Color.brandLight)
        }
        .buttonStyle(.plain)
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
    }
}

/// Large signed delta used by Compare.
struct BigDelta: View {
    let value: Double
    var body: some View {
        Text(value.signedUSD)
            .font(.system(size: 40, weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText(value: value))
            .foregroundStyle(value > 0.004 ? Color.positive : (value < -0.004 ? Color.negative : .white))
            .minimumScaleFactor(0.6)
            .lineLimit(1)
    }
}

extension Grade {
    /// Next grade up in the same track, if any.
    var nextUp: Grade? {
        let same = Grade.allCases.filter { $0.category == category && $0.level > level }
        if let n = same.min(by: { $0.level < $1.level }) { return n }
        if category == .priorEnlisted { return .o4 }
        return nil
    }
}

/// Bundled search index: military installations and U.S. cities → representative ZIP.
final class PlacesIndex {
    struct Place: Identifiable, Hashable {
        let id: String
        let title: String
        let subtitle: String
        let zip: String
        let isBase: Bool
    }
    private struct Raw: Decodable { let bases: [[String]]; let cities: [[String]] }

    static let shared = PlacesIndex()
    private var bases: [(name: String, zip: String, key: String)] = []
    private var cities: [(city: String, st: String, zip: String, key: String)] = []

    private init() {
        guard let url = Bundle.main.url(forResource: "places", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode(Raw.self, from: data) else { return }
        bases = raw.bases.compactMap { $0.count == 2 ? ($0[0], $0[1], Self.norm($0[0])) : nil }
        cities = raw.cities.compactMap { $0.count == 3 ? ($0[0], $0[1], $0[2], Self.norm("\($0[0]) \($0[1])")) : nil }
    }

    static func norm(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: ",", with: " ").replacingOccurrences(of: ".", with: "")
            .split(separator: " ").joined(separator: " ")
    }

    func search(_ text: String) -> [Place] {
        let q = Self.norm(text)
        guard q.count >= 2 else { return [] }
        let db = BAHDatabase.shared
        func area(_ zip: String) -> String {
            guard let db, let m = db.mhaIndex(forZIP: zip) else { return "" }
            return db.name(m)
        }
        let words = q.split(separator: " ").map(String.init)
        let b = bases.filter { item in words.allSatisfy { w in item.key.contains(w) } }.prefix(8)
            .map { Place(id: "b" + $0.name, title: $0.name, subtitle: "\($0.zip) · \(area($0.zip))", zip: $0.zip, isBase: true) }
        let starts = cities.filter { $0.key.hasPrefix(q) }
        let contains = starts.count < 20 ? cities.filter { c in !c.key.hasPrefix(q) && words.allSatisfy { w in c.key.contains(w) } } : []
        let c = (starts + contains).prefix(25)
            .map { Place(id: "c\($0.city)\($0.st)", title: "\($0.city), \($0.st)", subtitle: "\($0.zip) · \(area($0.zip))", zip: $0.zip, isBase: false) }
        return Array(b) + Array(c)
    }
}

/// Location picker: type a ZIP, a city ("San Diego") or a base ("Eglin", "Fort Bragg").
struct ZIPSheet: View {
    @Binding var zip: String
    var title = "Duty station"
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var query = ""
    @State private var results: [PlacesIndex.Place] = []

    var body: some View {
        let isZIP = !query.isEmpty && query.allSatisfy(\.isNumber)

        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("ZIP, city or base", text: $query)
                            .font(.title3.weight(.semibold))
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .focused($focused)
                            .submitLabel(.done)
                        if !query.isEmpty {
                            Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                .buttonStyle(.plain)
                        }
                    }
                } footer: {
                    if query.isEmpty {
                        Text("Try \"92136\", \"San Diego\", \"Eglin\" or \"Fort Bragg\". BAH is based on your duty station.")
                    }
                }

                if isZIP {
                    Section {
                        let z = String(query.prefix(5))
                        if z.count == 5, let db = BAHDatabase.shared, let m = db.mhaIndex(forZIP: z) {
                            Button { pick(z) } label: {
                                row(icon: "mappin.circle.fill", title: z, subtitle: "\(db.name(m)) (\(db.code(m)))", tint: .brandLight)
                            }
                        } else if z.count == 5 {
                            Label("ZIP not found in the DTMO table", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                        } else {
                            Text("Keep typing — 5 digits").foregroundStyle(.secondary)
                        }
                    }
                } else if !results.isEmpty {
                    let bases = results.filter(\.isBase)
                    let cities = results.filter { !$0.isBase }
                    if !bases.isEmpty {
                        Section("Installations") {
                            ForEach(bases) { p in
                                Button { pick(p.zip) } label: { row(icon: "building.columns.fill", title: p.title, subtitle: p.subtitle, tint: .orange) }
                            }
                        }
                    }
                    if !cities.isEmpty {
                        Section("Cities") {
                            ForEach(cities) { p in
                                Button { pick(p.zip) } label: { row(icon: "mappin.circle.fill", title: p.title, subtitle: p.subtitle, tint: .brandLight) }
                            }
                        }
                    }
                } else if query.count >= 2 {
                    Text("No matches. Try a ZIP code instead.").foregroundStyle(.secondary)
                }

                if !zip.isEmpty {
                    Section("Current") {
                        HStack {
                            row(icon: "checkmark.circle.fill", title: zip,
                                subtitle: BAHDatabase.shared?.mhaIndex(forZIP: zip).map { BAHDatabase.shared!.name($0) } ?? "", tint: .positive)
                            Spacer()
                            Button(role: .destructive) { zip = ""; dismiss() } label: {
                                Label("Clear", systemImage: "xmark.circle.fill").labelStyle(.titleAndIcon).font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .cancellationAction) {
                    if !zip.isEmpty {
                        Button("Clear", role: .destructive) { zip = ""; dismiss() }
                    }
                }
            }
            .onAppear { focused = true }
            .task(id: query) {
                // Debounce and search off the main thread so typing stays smooth.
                let q = query
                guard !q.isEmpty, !q.allSatisfy(\.isNumber) else { results = []; return }
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                let found = await Task.detached(priority: .userInitiated) { PlacesIndex.shared.search(q) }.value
                if !Task.isCancelled { results = found }
            }
        }
        .presentationDetents([.large])
    }

    private func pick(_ z: String) {
        zip = z
        dismiss()
    }

    private func row(icon: String, title: String, subtitle: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
