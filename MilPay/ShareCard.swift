import SwiftUI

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
