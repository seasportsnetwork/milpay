import Foundation

enum Branch: String, Codable, CaseIterable, Identifiable {
    case airForce = "Air Force"
    case spaceForce = "Space Force"
    case army = "Army"
    case navy = "Navy"
    case marines = "Marine Corps"
    case coastGuard = "Coast Guard"
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .airForce: return "airplane"
        case .spaceForce: return "globe.americas.fill"
        case .army: return "star.fill"
        case .navy: return "ferry.fill"
        case .marines: return "shield.fill"
        case .coastGuard: return "lifepreserver.fill"
        }
    }

    private var navalStyle: Bool { self == .navy || self == .coastGuard }

    func title(_ g: Grade) -> String {
        switch g.category {
        case .enlisted: return enlisted[g] ?? g.rawValue
        case .warrant: return warrant(g)
        case .officer: return officer(g)
        case .priorEnlisted:
            let base: Grade = g == .o1e ? .o1 : (g == .o2e ? .o2 : .o3)
            return officer(base) + " (prior enlisted)"
        }
    }

    private var enlisted: [Grade: String] {
        switch self {
        case .airForce:
            return [.e1: "Airman Basic", .e2: "Airman", .e3: "Airman First Class", .e4: "Senior Airman", .e5: "Staff Sergeant",
                    .e6: "Technical Sergeant", .e7: "Master Sergeant", .e8: "Senior Master Sergeant", .e9: "Chief Master Sergeant"]
        case .spaceForce:
            return [.e1: "Specialist 1", .e2: "Specialist 2", .e3: "Specialist 3", .e4: "Specialist 4", .e5: "Sergeant",
                    .e6: "Technical Sergeant", .e7: "Master Sergeant", .e8: "Senior Master Sergeant", .e9: "Chief Master Sergeant"]
        case .army:
            return [.e1: "Private", .e2: "Private (PV2)", .e3: "Private First Class", .e4: "Specialist / Corporal", .e5: "Sergeant",
                    .e6: "Staff Sergeant", .e7: "Sergeant First Class", .e8: "Master Sgt / First Sgt", .e9: "Sergeant Major"]
        case .navy, .coastGuard:
            return [.e1: "Seaman Recruit", .e2: "Seaman Apprentice", .e3: "Seaman", .e4: "Petty Officer 3rd Class", .e5: "Petty Officer 2nd Class",
                    .e6: "Petty Officer 1st Class", .e7: "Chief Petty Officer", .e8: "Senior Chief Petty Officer", .e9: "Master Chief Petty Officer"]
        case .marines:
            return [.e1: "Private", .e2: "Private First Class", .e3: "Lance Corporal", .e4: "Corporal", .e5: "Sergeant",
                    .e6: "Staff Sergeant", .e7: "Gunnery Sergeant", .e8: "Master Sgt / First Sgt", .e9: "Master Gunnery Sgt / Sgt Major"]
        }
    }

    private func warrant(_ g: Grade) -> String {
        let n = g.rawValue.dropFirst(2)
        if g == .w1 { return navalStyle ? "Warrant Officer" : "Warrant Officer 1" }
        return (navalStyle ? "Chief Warrant Officer " : "Chief Warrant Officer ") + n
    }

    private func officer(_ g: Grade) -> String {
        if navalStyle {
            let t: [Grade: String] = [.o1: "Ensign", .o2: "Lieutenant (JG)", .o3: "Lieutenant", .o4: "Lieutenant Commander",
                                      .o5: "Commander", .o6: "Captain", .o7: "Rear Admiral (LH)", .o8: "Rear Admiral",
                                      .o9: "Vice Admiral", .o10: "Admiral"]
            return t[g] ?? g.rawValue
        }
        let t: [Grade: String] = [.o1: "Second Lieutenant", .o2: "First Lieutenant", .o3: "Captain", .o4: "Major",
                                  .o5: "Lieutenant Colonel", .o6: "Colonel", .o7: "Brigadier General", .o8: "Major General",
                                  .o9: "Lieutenant General", .o10: "General"]
        return t[g] ?? g.rawValue
    }
}
