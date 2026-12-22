import Foundation
import Testing
@testable import CryptoInventory

@Suite("CodeLines")
struct CodeLinesTests {
    @Test func lineCommentIsBlankedAndPositionsKept() {
        let lines = CodeLines("let a = 1 // P256.KeyAgreement\nlet b = 2")
        #expect(lines.raw.count == 2)
        #expect(lines.codeOnly.count == 2)
        #expect(lines.codeOnly[0].count == lines.raw[0].count)
        #expect(!lines.codeOnly[0].contains("P256"))
        #expect(lines.codeOnly[1] == "let b = 2")
    }

    @Test func nestedBlockCommentAcrossLines() {
        let lines = CodeLines("/* a /* P256.Signing */ still comment\n Curve25519.Signing */ X")
        #expect(!lines.codeOnly[0].contains("P256"))
        #expect(!lines.codeOnly[1].contains("Curve25519"))
        #expect(lines.codeOnly[1].hasSuffix(" X"))
    }

    @Test func stringIsBlankedButCodeAfterAURLStringIsKept() {
        let lines = CodeLines(#"let u = "https://x.test/P256.Signing"; let k = P256.KeyAgreement.PrivateKey()"#)
        #expect(!lines.codeOnly[0].contains("P256.Signing"))
        #expect(lines.codeOnly[0].contains("P256.KeyAgreement.PrivateKey()"))
    }

    @Test func escapedQuoteDoesNotEndTheString() {
        let lines = CodeLines(#"let s = "a \" P256.Signing"; AES.GCM"#)
        #expect(!lines.codeOnly[0].contains("P256"))
        #expect(lines.codeOnly[0].contains("AES.GCM"))
    }

    @Test func multilineStringIsBlanked() {
        let lines = CodeLines("let s = \"\"\"\nP256.Signing\n\"\"\"\nChaChaPoly")
        #expect(lines.codeOnly.count == 4)
        #expect(!lines.codeOnly[1].contains("P256"))
        #expect(lines.codeOnly[3] == "ChaChaPoly")
    }

    @Test func rawStringWithInnerQuoteIsBlanked() {
        let lines = CodeLines(##"let s = #"say "P256.Signing" here"#; MLKEM768"##)
        #expect(!lines.codeOnly[0].contains("P256"))
        #expect(lines.codeOnly[0].contains("MLKEM768"))
    }

    @Test func compilerDirectiveHashIsCode() {
        let lines = CodeLines("#if canImport(CryptoKit)\nAES.GCM\n#endif")
        #expect(lines.codeOnly[0] == "#if canImport(CryptoKit)")
        #expect(lines.codeOnly[1] == "AES.GCM")
    }

    @Test func unterminatedStringEndsAtLineBreak() {
        let lines = CodeLines("let s = \"oops\nP256.Signing")
        #expect(lines.codeOnly[1] == "P256.Signing")
    }

    @Test func newlineFollowedByACombiningMarkKeepsLineCountsEqual() {
        let text = "let a = 1\n\u{301}let k = P256.KeyAgreement.PrivateKey()\n// x"
        let lines = CodeLines(text)
        #expect(lines.raw.count == 3)
        #expect(lines.codeOnly.count == lines.raw.count)
        let file = SourceFile(path: "U.swift", text: text)
        #expect(Scanner.scan([file]).map(\.line) == [2])
        let row = InventoryRow(id: "U", file: "U.swift", line: 3, evidence: "// x", algorithm: "ecdh-p256",
                               purpose: .keyEstablishment, dataLifetime: .years, status: .confirmed)
        #expect(Verifier.verify(Inventory(rows: [row]), against: [file]).rows.first?.problems == [.evidenceInCommentOrString])
    }

    @Test func fileEndingInACommentOrAHashIsHandledAtTheLastCharacter() {
        #expect(CodeLines("a //").codeOnly == ["a   "])
        #expect(CodeLines("a #").codeOnly == ["a #"])
    }

    @Test func windowsLineEndings() {
        let lines = CodeLines("a\r\nP256.Signing\r\n")
        #expect(lines.raw == ["a", "P256.Signing", ""])
    }
}

@Suite("Scanner")
struct ScannerTests {
    @Test func tokenNeedsIdentifierBoundaries() {
        #expect(!Scanner.containsToken("MLKEM768", in: "XWingMLKEM768X25519.PublicKey"))
        #expect(!Scanner.containsToken("XWingMLKEM768X25519", in: ".XWingMLKEM768X25519_SHA256_AES_GCM_256"))
        #expect(Scanner.containsToken("P256.KeyAgreement", in: "SecureEnclave.P256.KeyAgreement.PrivateKey()"))
        #expect(Scanner.containsToken("MLKEM768", in: "MLKEM768.PrivateKey()"))
        #expect(!Scanner.containsToken("AES.GCM", in: "AES.GCMX"))
        #expect(!Scanner.containsToken("AES.GCM", in: "xAES.GCM"))
        #expect(Scanner.containsToken("AES.GCM", in: " AES.GCM"))
        #expect(Scanner.containsToken("AES.GCM", in: "AES.GCM"))
        #expect(!Scanner.containsToken("AES.GCM", in: "AES.GC"))
        #expect(Scanner.containsToken("AES.GCM", in: "AES.GCM"))
        #expect(!Scanner.containsToken("", in: "anything"))
        #expect(!Scanner.containsToken("LONGER", in: "LONG"))
    }

    @Test func mentionsInCommentsAndStringsAreNotFindings() {
        let file = SourceFile(path: "A.swift", text: "// P256.Signing\nlet s = \"Curve25519.Signing\"\n")
        #expect(Scanner.scan([file]).isEmpty)
    }

    @Test func oneFindingPerLineAndAlgorithm() {
        let file = SourceFile(path: "A.swift", text: "let a: P256.Signing.PublicKey = P256.Signing.PrivateKey().publicKey")
        let findings = Scanner.scan([file])
        #expect(findings.count == 1)
        #expect(findings.first?.algorithm == "ecdsa-p256")
        #expect(findings.first?.line == 1)
    }

    @Test func twoRulesForOneAlgorithmOnOneLineGiveOneFinding() {
        let file = SourceFile(path: "A.swift", text: "_ = Insecure.MD5.hash(data: d); CC_MD5(p, n, out)")
        #expect(Scanner.scan([file]).map(\.algorithm) == ["md5"])
    }

    @Test func ruleAndCatalogSizesQuotedInTheArticle() {
        #expect(ScanRules.all.count == 22)
        #expect(AlgorithmCatalog.all.count == 22)
    }

    @Test func everyRuleAlgorithmIsInTheCatalog() {
        for rule in ScanRules.all {
            #expect(AlgorithmCatalog.info(for: rule.algorithm) != nil, "missing \(rule.algorithm)")
        }
    }

    @Test func catalogIDsAreUniqueAndLookupIgnoresCase() {
        let ids = AlgorithmCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(AlgorithmCatalog.info(for: "  ECDH-P256 ")?.id == "ecdh-p256")
        #expect(AlgorithmCatalog.info(for: "sha256") == nil)
    }

    @Test func sampleAppFindings() throws {
        let files = try SampleApp.files()
        let found = Scanner.scan(files).map { "\($0.file):\($0.line) \($0.algorithm)" }
        #expect(found == [
            "Auth/RequestSigner.swift:6 ed25519",
            "Backup/BackupKeyExchange.swift:7 ecdh-p256",
            "Backup/BackupKeyExchange.swift:10 ecdh-p256",
            "Chat/SessionKeys.swift:7 x-wing",
            "Legacy/LegacyKeychain.swift:8 rsa",
            "Storage/LocalVault.swift:9 aes-gcm",
            "Storage/LocalVault.swift:14 md5"
        ])
    }
}

/// The demo app's sample sources and seeded inventory, read from the repo.
enum SampleApp {
    static var root: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Demo/SampleApp")
    }

    static func files() throws -> [SourceFile] { try SourceLoader.swiftFiles(under: root) }

    static func seededInventory() throws -> Inventory {
        try InventoryLoader.decode(Data(contentsOf: root.appendingPathComponent("seeded-sample-inventory.json")))
    }
}
