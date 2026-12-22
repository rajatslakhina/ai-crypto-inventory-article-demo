import Foundation

public enum ReportText {
    public static func describe(_ problem: RowProblem) -> String {
        switch problem {
        case .duplicateID: return "another row has the same id"
        case .unknownAlgorithmID: return "algorithm is not an ID from the catalog"
        case .confirmedWithUnknownAlgorithm: return "marked confirmed but the algorithm is \"unknown\""
        case .missingLocation: return "confirmed row has no file or line"
        case .fileNotFound: return "file not found under the scanned root"
        case .lineOutOfRange(let count): return "line is outside the file (it has \(count) lines)"
        case .missingEvidence: return "no evidence text"
        case .evidenceTooWeak: return "evidence must include the API the scanner matched, or be the whole line"
        case .evidenceNotOnLine: return "evidence is not on the cited line"
        case .evidenceInCommentOrString: return "evidence is only in a comment or string on that line"
        case .algorithmMismatch(let ids): return "the scanner sees \(ids.joined(separator: ", ")) on that line"
        case .purposeMismatch(let purpose): return "the scanner says the purpose is \(purpose.rawValue)"
        case .unconfirmedWithoutSearchNotes: return "unconfirmed row does not say where the agent looked"
        }
    }

    public static func location(_ file: String?, _ line: Int?) -> String {
        guard let file else { return "(no location)" }
        guard let line else { return file }
        return "\(file):\(line)"
    }

    /// Plain-text report, as printed by `cbom-check`.
    public static func lines(_ report: VerificationReport) -> [String] {
        var out: [String] = []
        out.append("verdict: \(report.verdict.rawValue)")
        out.append("rows: \(report.rows.count) (rule-checked \(report.count(.ruleChecked)), evidence-only \(report.count(.evidenceOnly)), unconfirmed \(report.count(.unconfirmed)), rejected \(report.count(.rejected)))")
        out.append("missing from the inventory: \(report.missed.count)")
        if report.emptyInventory { out.append("FAIL: the inventory has no rows") }
        for result in report.rows where result.trust == .rejected {
            let why = result.problems.map(describe).joined(separator: "; ")
            out.append("REJECTED \(result.row.id) \(location(result.row.file, result.row.line)): \(why)")
        }
        for finding in report.missed {
            out.append("MISSING \(location(finding.file, finding.line)): \(finding.algorithm) (\(finding.token))")
        }
        for result in report.rows where result.trust == .evidenceOnly {
            out.append("READ IT \(result.row.id) \(location(result.row.file, result.row.line)): \(result.row.algorithm) is the agent's claim; no scanner rule confirms it")
        }
        for result in report.rows where result.trust == .unconfirmed {
            let looked = (result.row.lookedAt ?? []).joined(separator: ", ")
            out.append("FOLLOW UP \(result.row.id): \(result.row.note ?? result.row.algorithm) (looked at: \(looked))")
        }
        return out
    }
}
