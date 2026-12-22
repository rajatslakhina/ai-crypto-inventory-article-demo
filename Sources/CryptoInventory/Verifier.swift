import Foundation

/// Something wrong with one row of the agent's inventory.
public enum RowProblem: Sendable, Equatable, Hashable {
    case duplicateID
    case unknownAlgorithmID
    case confirmedWithUnknownAlgorithm
    case missingLocation
    case fileNotFound
    case lineOutOfRange(lineCount: Int)
    case missingEvidence
    /// A rule-checked row's evidence must include the API the scanner
    /// matched; any other row's evidence must be the whole line.
    case evidenceTooWeak
    case evidenceNotOnLine
    case evidenceInCommentOrString
    case algorithmMismatch(scannerSays: [String])
    case purposeMismatch(scannerSays: Purpose)
    case unconfirmedWithoutSearchNotes
}

/// How far a row has been checked.
public enum RowTrust: String, Sendable, Equatable {
    /// The cited line holds the evidence in code, and a scanner rule on that
    /// line agrees with the algorithm (and purpose, where the rule knows it).
    /// The data lifetime, and the purpose when the rule doesn't know it, are
    /// still the agent's claims.
    case ruleChecked
    /// The evidence is the whole cited line and is code, but no scanner rule
    /// confirms the algorithm (none matches the line, or the scanner has no
    /// rule for that algorithm), so it is the agent's claim. A person reads it.
    case evidenceOnly
    /// The agent says it could not confirm this use. A person must follow up.
    case unconfirmed
    /// The row has at least one problem and is not trusted.
    case rejected
}

public struct RowResult: Sendable, Equatable, Identifiable {
    public let row: InventoryRow
    public let trust: RowTrust
    public let problems: [RowProblem]
    public var id: String { row.id }

    public init(row: InventoryRow, trust: RowTrust, problems: [RowProblem]) {
        self.row = row
        self.trust = trust
        self.problems = problems
    }
}

public enum Verdict: String, Sendable, Equatable {
    case pass
    case fail
}

public struct VerificationReport: Sendable, Equatable {
    public let rows: [RowResult]
    /// (file, algorithm) pairs the scanner found in code that no passing row
    /// covers, each reported once at its first line.
    public let missed: [ScanFinding]
    /// True when the inventory had no rows at all.
    public let emptyInventory: Bool

    public init(rows: [RowResult], missed: [ScanFinding], emptyInventory: Bool) {
        self.rows = rows
        self.missed = missed
        self.emptyInventory = emptyInventory
    }

    /// `fail` if any row was rejected, any scanner finding was missed, or
    /// the inventory was empty. Rows that are `evidenceOnly` or
    /// `unconfirmed` do not fail the check; they are listed for a person.
    public var verdict: Verdict {
        (emptyInventory || !missed.isEmpty || rows.contains { $0.trust == .rejected }) ? .fail : .pass
    }

    public func count(_ trust: RowTrust) -> Int { rows.filter { $0.trust == trust }.count }
}

public enum Verifier {
    public static func verify(_ inventory: Inventory, against files: [SourceFile]) -> VerificationReport {
        let byPath = Dictionary(files.map { ($0.path, CodeLines($0.text)) }, uniquingKeysWith: { first, _ in first })
        var idCounts: [String: Int] = [:]
        for row in inventory.rows { idCounts[row.id, default: 0] += 1 }

        let results = inventory.rows.map { row -> RowResult in
            var problems: [RowProblem] = []
            if (idCounts[row.id] ?? 0) > 1 { problems.append(.duplicateID) }
            guard let info = AlgorithmCatalog.info(for: row.algorithm) else {
                problems.append(.unknownAlgorithmID)
                return RowResult(row: row, trust: .rejected, problems: problems)
            }

            if row.status == .unconfirmed {
                if (row.lookedAt ?? []).allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                    problems.append(.unconfirmedWithoutSearchNotes)
                }
                return RowResult(row: row, trust: problems.isEmpty ? .unconfirmed : .rejected, problems: problems)
            }

            if info.risk == .unknown { problems.append(.confirmedWithUnknownAlgorithm) }
            guard let path = row.file, let line = row.line else {
                problems.append(.missingLocation)
                return RowResult(row: row, trust: .rejected, problems: problems)
            }
            guard let lines = byPath[path] else {
                problems.append(.fileNotFound)
                return RowResult(row: row, trust: .rejected, problems: problems)
            }
            guard line >= 1, line <= lines.raw.count else {
                problems.append(.lineOutOfRange(lineCount: lines.raw.count))
                return RowResult(row: row, trust: .rejected, problems: problems)
            }
            let evidence = (row.evidence ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !evidence.isEmpty else {
                problems.append(.missingEvidence)
                return RowResult(row: row, trust: .rejected, problems: problems)
            }
            let rawLine = lines.raw[line - 1]
            let codeLine = lines.codeOnly[line - 1]
            switch locate(evidence, raw: rawLine, code: codeLine) {
            case .inCode:
                break
            case .onlyInCommentOrString:
                problems.append(.evidenceInCommentOrString)
                return RowResult(row: row, trust: .rejected, problems: problems)
            case .absent:
                problems.append(.evidenceNotOnLine)
                return RowResult(row: row, trust: .rejected, problems: problems)
            }

            let lineRules = Scanner.rules(matching: codeLine)
            if let rule = lineRules.first(where: { $0.algorithm == info.id }) {
                // Rule-checked: the evidence must include the API the scanner matched.
                if !Scanner.containsToken(rule.token, in: evidence) { problems.append(.evidenceTooWeak) }
                if let expected = rule.purpose, expected != row.purpose {
                    problems.append(.purposeMismatch(scannerSays: expected))
                }
                return RowResult(row: row, trust: problems.isEmpty ? .ruleChecked : .rejected, problems: problems)
            }
            let scannerKnowsClaim = ScanRules.all.contains { $0.algorithm == info.id }
            if scannerKnowsClaim && !lineRules.isEmpty {
                // The scanner could see the claimed algorithm, and sees something else here.
                let ids = Array(Set(lineRules.map(\.algorithm))).sorted()
                problems.append(.algorithmMismatch(scannerSays: ids))
                return RowResult(row: row, trust: .rejected, problems: problems)
            }
            // Evidence-only: no rule confirms the claim, so the evidence must be
            // the whole line (ignoring indentation and runs of spaces).
            if squash(evidence) != squash(rawLine) { problems.append(.evidenceTooWeak) }
            return RowResult(row: row, trust: problems.isEmpty ? .evidenceOnly : .rejected, problems: problems)
        }

        // The inventory is kept at one row per algorithm per file: a type
        // named on ten lines is still one use to migrate. A (file, algorithm)
        // pair the scanner finds is covered only by a row that passed the
        // rule check in the same file with the same algorithm.
        let covered = Set(results.filter { $0.trust == .ruleChecked }.compactMap { result -> String? in
            guard let file = result.row.file,
                  let info = AlgorithmCatalog.info(for: result.row.algorithm) else { return nil }
            return "\(file)\u{0}\(info.id)"
        })
        var reported = Set<String>()
        let missed = Scanner.scan(files).filter { finding in
            let key = "\(finding.file)\u{0}\(finding.algorithm)"
            guard !covered.contains(key) else { return false }
            return reported.insert(key).inserted
        }

        return VerificationReport(rows: results, missed: missed, emptyInventory: inventory.rows.isEmpty)
    }

    enum EvidenceLocation: Equatable { case inCode, onlyInCommentOrString, absent }

    /// Finds `evidence` on the line. It counts as code when at least one of
    /// its characters is code (not comment or string) at the same position.
    /// If it only matches after collapsing whitespace, positions are lost, so
    /// the collapsed code-only line must contain it whole.
    static func locate(_ evidence: String, raw: String, code: String) -> EvidenceLocation {
        let r = Array(raw), k = Array(code), e = Array(evidence)
        if !e.isEmpty, r.count == k.count, r.count >= e.count {
            var foundAnywhere = false
            var start = 0
            while start + e.count <= r.count {
                if Array(r[start..<(start + e.count)]) == e {
                    foundAnywhere = true
                    if k[start..<(start + e.count)].contains(where: { !$0.isWhitespace }) { return .inCode }
                }
                start += 1
            }
            if foundAnywhere { return .onlyInCommentOrString }
        }
        let squashed = squash(evidence)
        if squash(code).contains(squashed) { return .inCode }
        return squash(raw).contains(squashed) ? .onlyInCommentOrString : .absent
    }

    /// Collapses runs of whitespace so formatting differences don't matter.
    static func squash(_ s: String) -> String {
        s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}
