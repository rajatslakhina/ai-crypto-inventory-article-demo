import Foundation
import Testing
@testable import CryptoInventory

private let backup = SourceFile(path: "Backup.swift", text: """
import CryptoKit
struct B {
    let server: P256.KeyAgreement.PublicKey
    // P256.KeyAgreement in a comment
    func k() { let e = P256.KeyAgreement.PrivateKey(); _ = Data("backup-v1".utf8) }
    func t(_ d: Data, _ key: SymmetricKey) { _ = HMAC<SHA256>.authenticationCode(for: d, using: key) }
}
""")

private func row(
    _ id: String = "R1", file: String? = "Backup.swift", line: Int? = 5,
    evidence: String? = "P256.KeyAgreement.PrivateKey()", algorithm: String = "ecdh-p256",
    purpose: Purpose = .keyEstablishment, lifetime: DataLifetime = .years,
    status: AgentStatus = .confirmed, lookedAt: [String]? = nil
) -> InventoryRow {
    InventoryRow(id: id, file: file, line: line, evidence: evidence, algorithm: algorithm,
                 purpose: purpose, dataLifetime: lifetime, status: status, lookedAt: lookedAt)
}

private func verify(_ rows: [InventoryRow], _ files: [SourceFile] = [backup]) -> VerificationReport {
    Verifier.verify(Inventory(rows: rows), against: files)
}

@Suite("Verifier")
struct VerifierTests {
    @Test func cleanRowIsRuleCheckedAndCoversTheWholeFile() {
        let report = verify([row()])
        #expect(report.rows.first?.trust == .ruleChecked)
        #expect(report.rows.first?.problems == [])
        // The scanner also sees line 3 (the type); one row per algorithm per file covers it.
        #expect(report.missed.isEmpty)
        #expect(report.verdict == .pass)
    }

    @Test func evidenceWithAStringLiteralStillCountsAsCode() {
        let r = row(evidence: "let e = P256.KeyAgreement.PrivateKey(); _ = Data(\"backup-v1\".utf8)")
        #expect(verify([r]).rows.first?.trust == .ruleChecked)
    }

    @Test func evidenceMatchesAfterCollapsingWhitespace() {
        let r = row(evidence: "let e =   P256.KeyAgreement.PrivateKey();")
        #expect(verify([r]).rows.first?.trust == .ruleChecked)
    }

    @Test func emptyInventoryFails() {
        let report = verify([])
        #expect(report.emptyInventory)
        #expect(report.verdict == .fail)
    }

    @Test func emptyInventoryFailsEvenWithNoCryptoInTheCode() {
        let plain = SourceFile(path: "Plain.swift", text: "let x = 1")
        let report = verify([], [plain])
        #expect(report.missed.isEmpty)
        #expect(report.verdict == .fail)
    }

    @Test func rejectedRowAloneFails() {
        let notes = row("R2", file: nil, line: nil, evidence: nil, algorithm: "unknown", status: .unconfirmed)
        let report = verify([row(), notes])
        #expect(report.missed.isEmpty)
        #expect(report.rows.map(\.trust) == [.ruleChecked, .rejected])
        #expect(report.verdict == .fail)
    }

    @Test func missedFindingAloneFails() {
        let other = SourceFile(path: "Other.swift", text: "let k = Curve25519.Signing.PrivateKey()")
        let report = verify([row()], [backup, other])
        #expect(report.rows.allSatisfy { $0.trust == .ruleChecked })
        #expect(report.missed.map(\.file) == ["Other.swift"])
        #expect(report.verdict == .fail)
    }

    @Test func rowInAnotherFileDoesNotCover() {
        let other = SourceFile(path: "Other.swift", text: "let k = P256.KeyAgreement.PrivateKey()")
        let report = verify([row()], [backup, other])
        #expect(report.missed.map { "\($0.file):\($0.line)" } == ["Other.swift:1"])
    }

    @Test func evidenceOnlyAndUnconfirmedDoNotFail() {
        let hmac = row("R2", line: 6, evidence: "func t(_ d: Data, _ key: SymmetricKey) { _ = HMAC<SHA256>.authenticationCode(for: d, using: key) }",
                       algorithm: "hmac-sha256", purpose: .authentication, lifetime: .session)
        let kms = row("R3", file: nil, line: nil, evidence: nil, algorithm: "unknown",
                      status: .unconfirmed, lookedAt: ["server/"])
        let report = verify([row(), hmac, kms])
        #expect(report.rows.map(\.trust) == [.ruleChecked, .evidenceOnly, .unconfirmed])
        #expect(report.verdict == .pass)
        #expect(report.count(.evidenceOnly) == 1)
        #expect(report.count(.unconfirmed) == 1)
    }

    @Test func evidenceOnlyRowDoesNotCoverAFinding() {
        let hmac = row("R2", line: 6, evidence: "func t(_ d: Data, _ key: SymmetricKey) { _ = HMAC<SHA256>.authenticationCode(for: d, using: key) }",
                       algorithm: "ecdh-p256")
        let report = verify([hmac])
        #expect(report.rows.first?.trust == .evidenceOnly)
        #expect(report.missed.count == 1)
        #expect(report.verdict == .fail)
    }

    @Test func rejectedRowFailsAndDoesNotCover() {
        let report = verify([row(line: 4, evidence: "P256.KeyAgreement")])
        #expect(report.rows.first?.problems == [.evidenceInCommentOrString])
        #expect(report.rows.first?.trust == .rejected)
        #expect(report.missed.count == 1)
        #expect(report.verdict == .fail)
    }

    @Test(arguments: [
        (row(file: nil), RowProblem.missingLocation),
        (row(line: nil), RowProblem.missingLocation),
        (row(file: "Nope.swift"), RowProblem.fileNotFound),
        (row(line: 0), RowProblem.lineOutOfRange(lineCount: 7)),
        (row(line: 8), RowProblem.lineOutOfRange(lineCount: 7)),
        (row(evidence: nil), RowProblem.missingEvidence),
        (row(evidence: "   "), RowProblem.missingEvidence),
        (row(line: 3), RowProblem.evidenceNotOnLine),
        (row(algorithm: "sha256"), RowProblem.unknownAlgorithmID),
        (row(algorithm: "x25519"), RowProblem.algorithmMismatch(scannerSays: ["ecdh-p256"])),
        (row(purpose: .encryption), RowProblem.purposeMismatch(scannerSays: .keyEstablishment)),
        (row(status: .unconfirmed), RowProblem.unconfirmedWithoutSearchNotes),
        (row(status: .unconfirmed, lookedAt: []), RowProblem.unconfirmedWithoutSearchNotes),
        (row(status: .unconfirmed, lookedAt: [" "]), RowProblem.unconfirmedWithoutSearchNotes),
        (row(evidence: "let e ="), RowProblem.evidenceTooWeak),
        (row(line: 6, evidence: "HMAC<SHA256>", algorithm: "hmac-sha256", purpose: .authentication), RowProblem.evidenceTooWeak)
    ])
    func eachProblemRejectsTheRow(_ input: InventoryRow, _ expected: RowProblem) {
        let result = verify([input]).rows.first
        #expect(result?.trust == .rejected)
        #expect(result?.problems == [expected])
    }

    @Test func claimTheScannerCannotSeeIsEvidenceOnlyEvenBesideAnotherRule() {
        let line = "let b = try AES.GCM.seal(d, using: key); let t = HMAC<SHA256>.authenticationCode(for: d, using: key)"
        let file = SourceFile(path: "M.swift", text: line)
        let hmac = row(file: "M.swift", line: 1, evidence: line, algorithm: "hmac-sha256", purpose: .authentication)
        let wrong = row("R2", file: "M.swift", line: 1, evidence: line, algorithm: "x25519")
        let results = verify([hmac, wrong], [file]).rows
        #expect(results.map(\.trust) == [.evidenceOnly, .rejected])
        #expect(results[1].problems == [.algorithmMismatch(scannerSays: ["aes-gcm"])])
    }

    @Test func wholeLineEvidenceWithAStringLiteralCountsAsCode() {
        let line = #"let tag = Data("v1".utf8)"#
        let file = SourceFile(path: "T.swift", text: line)
        let r = row(file: "T.swift", line: 1, evidence: line, algorithm: "hmac-sha256", purpose: .authentication)
        #expect(verify([r], [file]).rows.first?.trust == .evidenceOnly)
    }

    @Test func spacingChangedEvidenceThatIsOnlyInACommentIsRejected() {
        // Exact text isn't on the line (extra spaces), so the collapsed-whitespace fallback decides.
        let r = row(line: 4, evidence: "P256.KeyAgreement   in a comment")
        #expect(verify([r]).rows.first?.problems == [.evidenceInCommentOrString])
    }

    @Test func unconfirmedRowWithNotesIsUnconfirmedNotRejected() {
        let r = row(file: nil, line: nil, evidence: nil, algorithm: "unknown", status: .unconfirmed, lookedAt: ["", "server/"])
        let result = verify([r]).rows.first
        #expect(result?.trust == .unconfirmed)
        #expect(result?.problems == [])
    }

    @Test func wholeLineEvidenceIgnoresIndentationAndSpaceRuns() {
        let hmac = row(line: 6, evidence: "func t(_ d: Data,   _ key: SymmetricKey) { _ = HMAC<SHA256>.authenticationCode(for: d, using: key) }",
                       algorithm: "hmac-sha256", purpose: .authentication)
        #expect(verify([hmac]).rows.first?.trust == .evidenceOnly)
    }

    @Test func lineBoundsAreInclusive() {
        let one = SourceFile(path: "One.swift", text: "let a = ChaChaPoly.self\nlet b = ChaChaPoly.self")
        let first = row(file: "One.swift", line: 1, evidence: "ChaChaPoly", algorithm: "chacha20-poly1305", purpose: .encryption)
        let last = row("R2", file: "One.swift", line: 2, evidence: "ChaChaPoly", algorithm: "chacha20-poly1305", purpose: .encryption)
        #expect(verify([first, last], [one]).rows.map(\.trust) == [.ruleChecked, .ruleChecked])
    }

    @Test func confirmedRowCannotSayUnknown() {
        let result = verify([row(algorithm: "unknown")]).rows.first
        #expect(result?.problems.contains(.confirmedWithUnknownAlgorithm) == true)
        #expect(result?.trust == .rejected)
    }

    @Test func duplicateIDsAreBothRejected() {
        let report = verify([row(), row()])
        #expect(report.rows.map(\.trust) == [.rejected, .rejected])
        #expect(report.rows.allSatisfy { $0.problems == [.duplicateID] })
    }

    @Test func ruleWithoutAPurposeAcceptsAnyPurpose() {
        let rsa = SourceFile(path: "K.swift", text: "let t = kSecAttrKeyTypeRSA")
        let r = row(file: "K.swift", line: 1, evidence: "kSecAttrKeyTypeRSA", algorithm: "rsa", purpose: .signature)
        #expect(verify([r], [rsa]).rows.first?.trust == .ruleChecked)
    }

    @Test func recordedLiveAgentRunPasses() throws {
        let url = SampleApp.root.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Evidence/live-run-1/cbom.json")
        let report = Verifier.verify(try InventoryLoader.decode(Data(contentsOf: url)), against: try SampleApp.files())
        #expect(report.verdict == .pass)
        #expect(report.rows.count == 9)
        #expect(report.count(.ruleChecked) == 6)
        #expect(report.rows.filter { $0.trust == .evidenceOnly }.map(\.row.algorithm) == ["aes-gcm", "hmac-sha256"])
        #expect(report.count(.unconfirmed) == 1)
        #expect(report.count(.rejected) == 0)
        #expect(report.missed.isEmpty)
        #expect(report.rows.contains { $0.row.algorithm == "rsa" && $0.trust == .ruleChecked })
    }

    @Test func seededSampleInventoryReport() throws {
        let report = Verifier.verify(try SampleApp.seededInventory(), against: try SampleApp.files())
        #expect(report.verdict == .fail)
        #expect(report.rows.count == 8)
        #expect(report.rows.filter { $0.trust == .ruleChecked }.map(\.id) == ["C1", "C3", "C5"])
        #expect(report.rows.filter { $0.trust == .evidenceOnly }.map(\.id) == ["C8"])
        #expect(report.rows.filter { $0.trust == .unconfirmed }.map(\.id) == ["C7"])
        let rejected = report.rows.filter { $0.trust == .rejected }
        #expect(rejected.map(\.id) == ["C2", "C4", "C6"])
        #expect(rejected.map(\.problems) == [
            [.evidenceNotOnLine],
            [.algorithmMismatch(scannerSays: ["md5"])],
            [.evidenceInCommentOrString]
        ])
        #expect(report.missed.map { "\($0.file):\($0.line) \($0.algorithm)" } == [
            "Auth/RequestSigner.swift:6 ed25519",
            "Legacy/LegacyKeychain.swift:8 rsa",
            "Storage/LocalVault.swift:14 md5"
        ])
    }
}
