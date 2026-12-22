import Foundation

/// The order to work through the inventory. Lower raw values come first.
public enum Priority: Int, Sendable, Comparable, CaseIterable {
    /// Quantum-vulnerable and not a signature, protecting data whose
    /// lifetime is `years` or `unknown`: data recorded today could be
    /// decrypted later ("harvest now, decrypt later").
    case harvestNowDecryptLater = 1
    /// MD5 or SHA-1: a problem today, without any quantum computer.
    case classicallyBroken = 2
    /// Quantum-vulnerable and not a signature, with a lifetime of
    /// `session`, `days` or `months`.
    case quantumVulnerableShortLived = 3
    /// A quantum-vulnerable signature. A future forgery matters only while
    /// something still trusts the signature, so it ranks after secrecy.
    case quantumVulnerableSignature = 4
    /// Post-quantum, hybrid or symmetric: nothing to change for this reason.
    case noAction = 5

    public static func < (lhs: Priority, rhs: Priority) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Where a ranked item came from.
public enum ItemSource: String, Sendable, Equatable {
    case ruleChecked
    case evidenceOnly
    /// The agent could not confirm it. Still ranked, flagged for a person.
    case unconfirmed
    /// Found by the scanner but missing from (or wrong in) the inventory.
    /// Its lifetime is unknown, so it ranks as long-lived.
    case missingFromInventory
}

public struct RankedItem: Sendable, Equatable, Identifiable {
    public let id: String
    public let file: String?
    public let line: Int?
    public let algorithm: String
    public let purpose: Purpose?
    public let dataLifetime: DataLifetime
    public let source: ItemSource
    public let priority: Priority
    /// The agent's note, if any (for unconfirmed rows it says what is suspected).
    public let note: String?

    public init(id: String, file: String?, line: Int?, algorithm: String, purpose: Purpose?,
                dataLifetime: DataLifetime, source: ItemSource, priority: Priority, note: String? = nil) {
        self.id = id
        self.file = file
        self.line = line
        self.algorithm = algorithm
        self.purpose = purpose
        self.dataLifetime = dataLifetime
        self.source = source
        self.priority = priority
        self.note = note
    }
}

public enum Ranking {
    /// The priority rule, exactly as documented on `Priority`.
    public static func priority(risk: QuantumRisk, purpose: Purpose?, lifetime: DataLifetime) -> Priority {
        switch risk {
        case .classicallyBroken:
            return .classicallyBroken
        case .quantumVulnerable, .unknown:
            if purpose == .signature { return .quantumVulnerableSignature }
            return lifetime >= .years ? .harvestNowDecryptLater : .quantumVulnerableShortLived
        case .postQuantum, .hybrid, .symmetric:
            return .noAction
        }
    }

    /// Ranks every trusted or flagged row plus every missed finding.
    /// Rejected rows are left out: their real code shows up as a missed
    /// finding when the scanner has a rule for it.
    public static func rank(_ report: VerificationReport) -> [RankedItem] {
        var items: [RankedItem] = []
        for result in report.rows where result.trust != .rejected {
            guard let info = AlgorithmCatalog.info(for: result.row.algorithm) else { continue }
            let source: ItemSource
            switch result.trust {
            case .ruleChecked: source = .ruleChecked
            case .evidenceOnly: source = .evidenceOnly
            case .unconfirmed: source = .unconfirmed
            case .rejected: continue
            }
            items.append(RankedItem(
                id: result.row.id, file: result.row.file, line: result.row.line,
                algorithm: info.id, purpose: result.row.purpose,
                dataLifetime: result.row.dataLifetime, source: source,
                priority: priority(risk: info.risk, purpose: result.row.purpose, lifetime: result.row.dataLifetime),
                note: result.row.note))
        }
        for finding in report.missed {
            let risk = AlgorithmCatalog.info(for: finding.algorithm)?.risk ?? .unknown
            items.append(RankedItem(
                id: "scan:\(finding.file):\(finding.line):\(finding.algorithm)",
                file: finding.file, line: finding.line, algorithm: finding.algorithm,
                purpose: finding.purpose, dataLifetime: .unknown, source: .missingFromInventory,
                priority: priority(risk: risk, purpose: finding.purpose, lifetime: .unknown)))
        }
        return items.sorted { a, b in
            if a.priority != b.priority { return a.priority < b.priority }
            if a.dataLifetime != b.dataLifetime { return a.dataLifetime > b.dataLifetime }
            switch (a.file, b.file) {
            case let (x?, y?) where x != y: return x < y
            case (nil, _?): return false
            case (_?, nil): return true
            default: break
            }
            if (a.line ?? Int.max) != (b.line ?? Int.max) { return (a.line ?? Int.max) < (b.line ?? Int.max) }
            return a.id < b.id
        }
    }
}
