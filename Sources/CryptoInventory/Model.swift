/// What a piece of cryptography is used for.
public enum Purpose: String, Codable, Sendable, CaseIterable {
    case keyEstablishment
    case signature
    case encryption
    case hashing
    case authentication
}

/// How long the data protected by a use of cryptography must stay secret
/// (or, for a signature, stay trusted). `unknown` is ranked as the longest.
public enum DataLifetime: String, Codable, Sendable, CaseIterable, Comparable {
    case session
    case days
    case months
    case years
    case unknown

    /// Ordering used for ranking: `unknown` sorts as the longest lifetime.
    var rank: Int {
        switch self {
        case .session: return 0
        case .days: return 1
        case .months: return 2
        case .years: return 3
        case .unknown: return 4
        }
    }

    public static func < (lhs: DataLifetime, rhs: DataLifetime) -> Bool { lhs.rank < rhs.rank }
}

/// Whether the agent says it saw the use in code (`confirmed`) or only
/// suspects it and could not find it (`unconfirmed`).
public enum AgentStatus: String, Codable, Sendable {
    case confirmed
    case unconfirmed
}

/// One row of the inventory an agent writes. This is the JSON shape the
/// README's prompt asks for.
public struct InventoryRow: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    /// Path relative to the scanned root. Required when `status` is `confirmed`.
    public var file: String?
    /// 1-based line number. Required when `status` is `confirmed`.
    public var line: Int?
    /// The code the agent says is on that line, copied verbatim.
    public var evidence: String?
    /// An algorithm ID from `AlgorithmCatalog` (for example `ecdh-p256`).
    public var algorithm: String
    public var purpose: Purpose
    public var dataLifetime: DataLifetime
    public var status: AgentStatus
    /// For `unconfirmed` rows: where the agent looked before giving up.
    public var lookedAt: [String]?
    public var note: String?

    public init(
        id: String,
        file: String? = nil,
        line: Int? = nil,
        evidence: String? = nil,
        algorithm: String,
        purpose: Purpose,
        dataLifetime: DataLifetime,
        status: AgentStatus,
        lookedAt: [String]? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.file = file
        self.line = line
        self.evidence = evidence
        self.algorithm = algorithm
        self.purpose = purpose
        self.dataLifetime = dataLifetime
        self.status = status
        self.lookedAt = lookedAt
        self.note = note
    }
}

/// The file the agent writes: a list of rows.
public struct Inventory: Codable, Sendable, Equatable {
    public var rows: [InventoryRow]
    public init(rows: [InventoryRow]) { self.rows = rows }
}

/// A Swift source file to scan, with a path relative to the scanned root.
public struct SourceFile: Sendable, Equatable {
    public var path: String
    public var text: String
    public init(path: String, text: String) {
        self.path = path
        self.text = text
    }
}
