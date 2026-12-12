import Foundation

/// 2023–2026 BAH for every Military Housing Area plus the DTMO ZIP → MHA map.
/// Source: DTMO BAH ASCII files (bundled as bah.json).
final class BAHDatabase: Decodable {
    struct YearRates: Decodable {
        let w: [[Int]?]
        let wo: [[Int]?]
    }

    let grades: [String]
    let mhas: [String]
    let names: [String]
    let years: [String: YearRates]
    let zips: [[Int]]   // [startZip, endZip, mhaIndex], sorted

    static let shared: BAHDatabase? = {
        guard let url = Bundle.main.url(forResource: "bah", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(BAHDatabase.self, from: data)
    }()

    var availableYears: [Int] { years.keys.compactMap(Int.init).sorted() }
    var latestYear: Int { availableYears.last ?? 2026 }

    func mhaIndex(forZIP zip: String) -> Int? {
        let digits = zip.filter(\.isNumber)
        guard digits.count == 5, let z = Int(digits) else { return nil }
        var lo = 0, hi = zips.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            let r = zips[mid]
            if z < r[0] { hi = mid - 1 } else if z > r[1] { lo = mid + 1 } else { return r[2] }
        }
        return nil
    }

    func code(_ mha: Int) -> String { mhas[mha] }

    func name(_ mha: Int) -> String {
        names[mha].capitalized
            .replacingOccurrences(of: "Afb", with: "AFB")
            .replacingOccurrences(of: "Nas ", with: "NAS ")
            .fixedStateSuffix
    }

    /// Monthly BAH. Years after the newest published table reuse the newest table.
    func rate(year: Int, mha: Int, grade: Grade, dependents: Bool) -> Double? {
        let y = min(year, latestYear)
        guard let table = years[String(y)],
              let gi = grades.firstIndex(of: grade.rawValue) else { return nil }
        let rows = dependents ? table.w : table.wo
        guard mha < rows.count, let row = rows[mha] else { return nil }
        return Double(row[gi])
    }
}

private extension String {
    /// "Washington, Dc Metro Area" → keep a two-letter state suffix uppercase.
    var fixedStateSuffix: String {
        guard let comma = lastIndex(of: ",") else { return self }
        let tail = self[index(after: comma)...].trimmingCharacters(in: .whitespaces)
        let parts = tail.split(separator: " ", maxSplits: 1)
        guard let st = parts.first, st.count == 2 else { return self }
        let rest = parts.count > 1 ? " " + parts[1] : ""
        return String(self[..<comma]) + ", " + st.uppercased() + rest
    }
}
