import Foundation
import Testing
@testable import CryptoInventory

@Suite("Ranking")
struct RankingTests {
    @Test func lifetimeBoundaryForHarvestNowDecryptLater() {
        #expect(Ranking.priority(risk: .quantumVulnerable, purpose: .keyEstablishment, lifetime: .months) == .quantumVulnerableShortLived)
        #expect(Ranking.priority(risk: .quantumVulnerable, purpose: .keyEstablishment, lifetime: .years) == .harvestNowDecryptLater)
        #expect(Ranking.priority(risk: .quantumVulnerable, purpose: .keyEstablishment, lifetime: .unknown) == .harvestNowDecryptLater)
        #expect(Ranking.priority(risk: .quantumVulnerable, purpose: .encryption, lifetime: .session) == .quantumVulnerableShortLived)
    }

    @Test func signaturesRankAfterSecrecyWhateverTheLifetime() {
        for lifetime in DataLifetime.allCases {
            #expect(Ranking.priority(risk: .quantumVulnerable, purpose: .signature, lifetime: lifetime) == .quantumVulnerableSignature)
        }
    }

    @Test func unknownRiskAndMissingPurposeAreTreatedAsVulnerableSecrecy() {
        #expect(Ranking.priority(risk: .unknown, purpose: .encryption, lifetime: .years) == .harvestNowDecryptLater)
        #expect(Ranking.priority(risk: .quantumVulnerable, purpose: nil, lifetime: .unknown) == .harvestNowDecryptLater)
        #expect(Ranking.priority(risk: .unknown, purpose: .signature, lifetime: .years) == .quantumVulnerableSignature)
    }

    @Test func otherRisks() {
        #expect(Ranking.priority(risk: .classicallyBroken, purpose: .hashing, lifetime: .session) == .classicallyBroken)
        #expect(Ranking.priority(risk: .postQuantum, purpose: .keyEstablishment, lifetime: .years) == .noAction)
        #expect(Ranking.priority(risk: .hybrid, purpose: .keyEstablishment, lifetime: .unknown) == .noAction)
        #expect(Ranking.priority(risk: .symmetric, purpose: .encryption, lifetime: .years) == .noAction)
    }

    @Test func lifetimeOrderTreatsUnknownAsLongest() {
        #expect(DataLifetime.allCases.sorted() == [.session, .days, .months, .years, .unknown])
        #expect(Priority.allCases.sorted().map(\.rawValue) == [1, 2, 3, 4, 5])
    }

    @Test func tieBreakersAreFileThenLineThenIDAndNoFileLast() {
        func r(_ id: String, _ file: String?, _ line: Int?) -> RowResult {
            let row = InventoryRow(id: id, file: file, line: line, evidence: "x", algorithm: "aes-gcm",
                                   purpose: .encryption, dataLifetime: .years, status: .confirmed)
            return RowResult(row: row, trust: .ruleChecked, problems: [])
        }
        let report = VerificationReport(
            rows: [r("E", nil, 1), r("D", "B.swift", 2), r("C", "B.swift", 1), r("B", "A.swift", 9), r("A2", "A.swift", 9), r("A1", "A.swift", 9)],
            missed: [], emptyInventory: false)
        #expect(Ranking.rank(report).map(\.id) == ["A1", "A2", "B", "C", "D", "E"])
        let reversed = VerificationReport(rows: report.rows.reversed(), missed: [], emptyInventory: false)
        #expect(Ranking.rank(reversed).map(\.id) == ["A1", "A2", "B", "C", "D", "E"])
    }

    @Test func seededSampleRanking() throws {
        let report = Verifier.verify(try SampleApp.seededInventory(), against: try SampleApp.files())
        let ranked = Ranking.rank(report)
        #expect(ranked.map(\.id) == [
            "scan:Legacy/LegacyKeychain.swift:8:rsa",
            "C1",
            "C7",
            "scan:Storage/LocalVault.swift:14:md5",
            "scan:Auth/RequestSigner.swift:6:ed25519",
            "C3",
            "C5",
            "C8"
        ])
        #expect(ranked.map(\.priority) == [
            .harvestNowDecryptLater, .harvestNowDecryptLater, .harvestNowDecryptLater,
            .classicallyBroken, .quantumVulnerableSignature, .noAction, .noAction, .noAction
        ])
        #expect(ranked.first?.source == .missingFromInventory)
        #expect(ranked[2].source == .unconfirmed)
        #expect(ranked[2].note == "Server-side wrapping of backup keys")
        #expect(ranked[2].file == nil)
    }
}

@Suite("Loading")
struct LoadingTests {
    @Test func decodesAndRoundTrips() throws {
        let inventory = try SampleApp.seededInventory()
        #expect(inventory.rows.count == 8)
        let again = try InventoryLoader.decode(try JSONEncoder().encode(inventory))
        #expect(again == inventory)
    }

    @Test func unknownEnumValueIsAnErrorNotASkip() {
        let json = #"{"rows":[{"id":"A","algorithm":"rsa","purpose":"vibes","dataLifetime":"years","status":"confirmed"}]}"#
        #expect(throws: LoadError.self) { try InventoryLoader.decode(Data(json.utf8)) }
    }

    @Test func missingRequiredKeyIsAnError() {
        let json = #"{"rows":[{"id":"A","purpose":"signature","dataLifetime":"years","status":"confirmed"}]}"#
        #expect(throws: LoadError.self) { try InventoryLoader.decode(Data(json.utf8)) }
        #expect(throws: LoadError.self) { try InventoryLoader.decode(Data()) }
    }

    @Test func walksSwiftFilesSkippingHiddenAndBuild() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cbom-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default
        for dir in ["Sub", ".git", ".build", "Pkg/.build"] {
            try fm.createDirectory(at: root.appendingPathComponent(dir), withIntermediateDirectories: true)
        }
        try "a".write(to: root.appendingPathComponent("A.swift"), atomically: true, encoding: .utf8)
        try "b".write(to: root.appendingPathComponent("Sub/B.swift"), atomically: true, encoding: .utf8)
        try "x".write(to: root.appendingPathComponent("Sub/notes.md"), atomically: true, encoding: .utf8)
        try "h".write(to: root.appendingPathComponent(".git/H.swift"), atomically: true, encoding: .utf8)
        try "c".write(to: root.appendingPathComponent(".build/C.swift"), atomically: true, encoding: .utf8)
        try "d".write(to: root.appendingPathComponent("Pkg/.build/D.swift"), atomically: true, encoding: .utf8)
        let files = try SourceLoader.swiftFiles(under: root)
        #expect(files.map(\.path) == ["A.swift", "Sub/B.swift"])
    }

    @Test func symlinkOutsideTheRootIsAnError() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("cbom-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: base) }
        let root = base.appendingPathComponent("root"), outside = base.appendingPathComponent("outside")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        try "a".write(to: root.appendingPathComponent("A.swift"), atomically: true, encoding: .utf8)
        try "x".write(to: outside.appendingPathComponent("X.swift"), atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(at: root.appendingPathComponent("Link.swift"), withDestinationURL: outside.appendingPathComponent("X.swift"))
        #expect(throws: LoadError.self) { try SourceLoader.swiftFiles(under: root) }
    }

    @Test func emptyFolderAndMissingFolderFail() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cbom-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(throws: LoadError.noSwiftFiles(root.path)) { try SourceLoader.swiftFiles(under: root) }
        let missing = root.appendingPathComponent("nope")
        #expect(throws: LoadError.notADirectory(missing.path)) { try SourceLoader.swiftFiles(under: missing) }
    }

    @Test func reportTextForTheSeededSample() throws {
        let report = Verifier.verify(try SampleApp.seededInventory(), against: try SampleApp.files())
        let text = ReportText.lines(report)
        #expect(text[0] == "verdict: fail")
        #expect(text[1] == "rows: 8 (rule-checked 3, evidence-only 1, unconfirmed 1, rejected 3)")
        #expect(text[2] == "missing from the inventory: 3")
        #expect(text.contains("REJECTED C4 Storage/LocalVault.swift:14: the scanner sees md5 on that line"))
        #expect(text.contains("MISSING Legacy/LegacyKeychain.swift:8: rsa (kSecAttrKeyTypeRSA)"))
    }
}
