import Foundation

/// A source pattern the scanner knows. `purpose` is nil when the API alone
/// does not say what the key is for (a `SecKey` can sign or decrypt).
public struct ScanRule: Sendable, Equatable {
    public let token: String
    public let algorithm: String
    public let purpose: Purpose?

    public init(token: String, algorithm: String, purpose: Purpose?) {
        self.token = token
        self.algorithm = algorithm
        self.purpose = purpose
    }
}

/// A use of cryptography the scanner found in code (not in a comment or a
/// string literal).
public struct ScanFinding: Sendable, Equatable, Hashable {
    public let file: String
    public let line: Int
    public let token: String
    public let algorithm: String
    public let purpose: Purpose?

    public init(file: String, line: Int, token: String, algorithm: String, purpose: Purpose?) {
        self.file = file
        self.line = line
        self.token = token
        self.algorithm = algorithm
        self.purpose = purpose
    }
}

public enum ScanRules {
    /// The patterns the scanner matches. Deliberately small: it is a floor
    /// that checks the agent, not a complete inventory tool.
    public static let all: [ScanRule] = [
        ScanRule(token: "P256.KeyAgreement", algorithm: "ecdh-p256", purpose: .keyEstablishment),
        ScanRule(token: "P384.KeyAgreement", algorithm: "ecdh-p384", purpose: .keyEstablishment),
        ScanRule(token: "P521.KeyAgreement", algorithm: "ecdh-p521", purpose: .keyEstablishment),
        ScanRule(token: "Curve25519.KeyAgreement", algorithm: "x25519", purpose: .keyEstablishment),
        ScanRule(token: "P256.Signing", algorithm: "ecdsa-p256", purpose: .signature),
        ScanRule(token: "P384.Signing", algorithm: "ecdsa-p384", purpose: .signature),
        ScanRule(token: "P521.Signing", algorithm: "ecdsa-p521", purpose: .signature),
        ScanRule(token: "Curve25519.Signing", algorithm: "ed25519", purpose: .signature),
        ScanRule(token: "kSecAttrKeyTypeRSA", algorithm: "rsa", purpose: nil),
        ScanRule(token: "kSecAttrKeyTypeECSECPrimeRandom", algorithm: "ecc-seckey", purpose: nil),
        ScanRule(token: "MLKEM768", algorithm: "ml-kem-768", purpose: .keyEstablishment),
        ScanRule(token: "MLKEM1024", algorithm: "ml-kem-1024", purpose: .keyEstablishment),
        ScanRule(token: "XWingMLKEM768X25519", algorithm: "x-wing", purpose: .keyEstablishment),
        ScanRule(token: "MLDSA65", algorithm: "ml-dsa-65", purpose: .signature),
        ScanRule(token: "MLDSA87", algorithm: "ml-dsa-87", purpose: .signature),
        ScanRule(token: "AES.GCM", algorithm: "aes-gcm", purpose: .encryption),
        ScanRule(token: "ChaChaPoly", algorithm: "chacha20-poly1305", purpose: .encryption),
        ScanRule(token: "AES.KeyWrap", algorithm: "aes-keywrap", purpose: .encryption),
        ScanRule(token: "Insecure.MD5", algorithm: "md5", purpose: .hashing),
        ScanRule(token: "Insecure.SHA1", algorithm: "sha1", purpose: .hashing),
        ScanRule(token: "CC_MD5", algorithm: "md5", purpose: .hashing),
        ScanRule(token: "CC_SHA1", algorithm: "sha1", purpose: .hashing)
    ]
}

public enum Scanner {
    /// Finds every rule token in code, one finding per (line, algorithm).
    public static func scan(_ files: [SourceFile], rules: [ScanRule] = ScanRules.all) -> [ScanFinding] {
        var findings: [ScanFinding] = []
        for file in files {
            let code = CodeLines(file.text)
            for (index, line) in code.codeOnly.enumerated() {
                var seen = Set<String>()
                for rule in rules where containsToken(rule.token, in: line) {
                    guard seen.insert(rule.algorithm).inserted else { continue }
                    findings.append(ScanFinding(
                        file: file.path, line: index + 1, token: rule.token,
                        algorithm: rule.algorithm, purpose: rule.purpose))
                }
            }
        }
        return findings
    }

    /// The rules that match one line of code-only text.
    static func rules(matching line: String, rules: [ScanRule] = ScanRules.all) -> [ScanRule] {
        rules.filter { containsToken($0.token, in: line) }
    }

    /// True when `token` appears with no identifier character directly
    /// before or after it, so `MLKEM768` does not match inside
    /// `XWingMLKEM768X25519`.
    static func containsToken(_ token: String, in line: String) -> Bool {
        let chars = Array(line)
        let needle = Array(token)
        guard !needle.isEmpty, chars.count >= needle.count else { return false }
        var start = 0
        while start + needle.count <= chars.count {
            if Array(chars[start..<(start + needle.count)]) == needle {
                let before: Character? = start > 0 ? chars[start - 1] : nil
                let afterIndex = start + needle.count
                let after: Character? = afterIndex < chars.count ? chars[afterIndex] : nil
                if !isIdentifier(before) && !isIdentifier(after) { return true }
            }
            start += 1
        }
        return false
    }

    static func isIdentifier(_ c: Character?) -> Bool {
        guard let c else { return false }
        return c == "_" || c.isLetter || c.isNumber
    }
}
