import Foundation

/// What a future quantum computer, or plain classical cryptanalysis, means
/// for an algorithm.
public enum QuantumRisk: String, Codable, Sendable {
    /// Public-key cryptography that Shor's algorithm would break (RSA, ECC).
    case quantumVulnerable
    /// A post-quantum algorithm (ML-KEM, ML-DSA).
    case postQuantum
    /// Classical and post-quantum combined (X-Wing).
    case hybrid
    /// Symmetric cryptography at sizes not considered at quantum risk here.
    case symmetric
    /// Already broken without a quantum computer (MD5, SHA-1).
    case classicallyBroken
    /// The agent could not tell. Ranked as quantum-vulnerable.
    case unknown
}

/// The fixed vocabulary of algorithm IDs the agent must use.
public struct AlgorithmInfo: Sendable, Equatable {
    public let id: String
    public let name: String
    public let risk: QuantumRisk

    public init(id: String, name: String, risk: QuantumRisk) {
        self.id = id
        self.name = name
        self.risk = risk
    }
}

public enum AlgorithmCatalog {
    public static let all: [AlgorithmInfo] = [
        AlgorithmInfo(id: "ecdh-p256", name: "ECDH P-256", risk: .quantumVulnerable),
        AlgorithmInfo(id: "ecdh-p384", name: "ECDH P-384", risk: .quantumVulnerable),
        AlgorithmInfo(id: "ecdh-p521", name: "ECDH P-521", risk: .quantumVulnerable),
        AlgorithmInfo(id: "x25519", name: "X25519", risk: .quantumVulnerable),
        AlgorithmInfo(id: "ecdsa-p256", name: "ECDSA P-256", risk: .quantumVulnerable),
        AlgorithmInfo(id: "ecdsa-p384", name: "ECDSA P-384", risk: .quantumVulnerable),
        AlgorithmInfo(id: "ecdsa-p521", name: "ECDSA P-521", risk: .quantumVulnerable),
        AlgorithmInfo(id: "ed25519", name: "Ed25519", risk: .quantumVulnerable),
        AlgorithmInfo(id: "rsa", name: "RSA (SecKey)", risk: .quantumVulnerable),
        AlgorithmInfo(id: "ecc-seckey", name: "EC key (SecKey)", risk: .quantumVulnerable),
        AlgorithmInfo(id: "ml-kem-768", name: "ML-KEM-768", risk: .postQuantum),
        AlgorithmInfo(id: "ml-kem-1024", name: "ML-KEM-1024", risk: .postQuantum),
        AlgorithmInfo(id: "x-wing", name: "X-Wing (ML-KEM-768 + X25519)", risk: .hybrid),
        AlgorithmInfo(id: "ml-dsa-65", name: "ML-DSA-65", risk: .postQuantum),
        AlgorithmInfo(id: "ml-dsa-87", name: "ML-DSA-87", risk: .postQuantum),
        AlgorithmInfo(id: "aes-gcm", name: "AES-GCM", risk: .symmetric),
        AlgorithmInfo(id: "chacha20-poly1305", name: "ChaCha20-Poly1305", risk: .symmetric),
        AlgorithmInfo(id: "aes-keywrap", name: "AES Key Wrap", risk: .symmetric),
        AlgorithmInfo(id: "hmac-sha256", name: "HMAC-SHA256", risk: .symmetric),
        AlgorithmInfo(id: "md5", name: "MD5", risk: .classicallyBroken),
        AlgorithmInfo(id: "sha1", name: "SHA-1", risk: .classicallyBroken),
        AlgorithmInfo(id: "unknown", name: "Unknown algorithm", risk: .unknown)
    ]

    /// Looks up an ID, ignoring case and surrounding whitespace.
    public static func info(for id: String) -> AlgorithmInfo? {
        let key = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return all.first { $0.id == key }
    }
}
