import SwiftUI

extension Double {
    var usd: String { formatted(.currency(code: "USD")) }
    var usd0: String { formatted(.currency(code: "USD").precision(.fractionLength(0))) }
    var signedUSD: String { (self >= 0 ? "+" : "−") + abs(self).usd }
    var signedUSD0: String { (self >= 0 ? "+" : "−") + abs(self).usd0 }
    var pctString: String { formatted(.percent.precision(.fractionLength(1))) }
    var compactUSD: String {
        let a = abs(self)
        let (v, suffix): (Double, String) = a >= 1_000_000 ? (a / 1_000_000, "M") : (a >= 1_000 ? (a / 1_000, "K") : (a, ""))
        return (self < 0 ? "-" : "") + "$" + v.formatted(.number.precision(.fractionLength(0...1))) + suffix
    }
    var signedPct: String { (self >= 0 ? "+" : "−") + abs(self).pctString }
}

extension Color {
    static let brand = Color(red: 0.11, green: 0.27, blue: 0.53)
    static let brandLight = Color(red: 0.24, green: 0.52, blue: 0.86)
}

struct Card<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title).font(.headline)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct AmountRow: View {
    var label: String
    var amount: Double
    var detail: String? = nil
    var negative = false
    var bold = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).fontWeight(bold ? .semibold : .regular)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text((negative ? "−" : "") + amount.usd)
                .monospacedDigit()
                .fontWeight(bold ? .semibold : .regular)
                .foregroundStyle(negative ? Color.red.opacity(0.85) : Color.primary)
        }
    }
}

struct DeltaText: View {
    var delta: Double
    var percent: Double?

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: delta > 0.004 ? "arrow.up.right" : (delta < -0.004 ? "arrow.down.right" : "equal"))
                .font(.caption.bold())
            Text(delta.signedUSD).monospacedDigit()
            if let percent, percent.isFinite {
                Text("(\(percent.signedPct))").foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .foregroundStyle(delta > 0.004 ? Color.green : (delta < -0.004 ? Color.red : Color.secondary))
    }
}

struct YearPicker: View {
    var years: [PayYear]
    @Binding var selection: Int

    var body: some View {
        Picker("Year", selection: $selection) {
            ForEach(years) { y in
                Text(y.shortLabel).tag(y.year)
            }
        }
        .pickerStyle(.segmented)
    }
}
