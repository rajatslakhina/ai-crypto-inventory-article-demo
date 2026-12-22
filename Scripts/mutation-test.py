#!/usr/bin/env python3
"""Flips each guard and comparison once and checks that `swift test` fails.

Each pattern must occur exactly once in its file (checked before any run),
so a refactor that moves code makes this script fail loudly instead of
silently testing nothing. Restores every file afterwards.
Not mutated, as equivalent: in Verifier.locate, `r.count == k.count` and `r.count >= e.count`
(the whitespace-collapsed fallback gives the same answer when either guard is changed).
Usage: python3 Scripts/mutation-test.py   (exit 0 only if every mutant is killed)
"""
import pathlib, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
S = "Sources/CryptoInventory/"
MUTANTS = [
    (S + "Verifier.swift", "guard line >= 1, line <= lines.raw.count", "guard line >= 0, line <= lines.raw.count"),
    (S + "Verifier.swift", "guard line >= 1, line <= lines.raw.count", "guard line >= 1, line < lines.raw.count"),
    (S + "Verifier.swift", "if (idCounts[row.id] ?? 0) > 1 {", "if (idCounts[row.id] ?? 0) > 2 {"),
    (S + "Verifier.swift", "(emptyInventory || !missed.isEmpty || rows.contains { $0.trust == .rejected })", "(!missed.isEmpty || rows.contains { $0.trust == .rejected })"),
    (S + "Verifier.swift", "(emptyInventory || !missed.isEmpty || rows.contains { $0.trust == .rejected })", "(emptyInventory || rows.contains { $0.trust == .rejected })"),
    (S + "Verifier.swift", "(emptyInventory || !missed.isEmpty || rows.contains { $0.trust == .rejected })", "(emptyInventory || !missed.isEmpty)"),
    (S + "Verifier.swift", "let covered = Set(results.filter { $0.trust == .ruleChecked }", "let covered = Set(results.filter { $0.trust != .unconfirmed }"),
    (S + "Verifier.swift", "if let expected = rule.purpose, expected != row.purpose {", "if let expected = rule.purpose, expected == row.purpose {"),
    (S + "Verifier.swift", "if info.risk == .unknown { problems.append(.confirmedWithUnknownAlgorithm) }", ""),
    (S + "Verifier.swift", "if k[start..<(start + e.count)].contains(where: { !$0.isWhitespace }) { return .inCode }", "return .inCode"),
    (S + "Verifier.swift", "guard !covered.contains(key) else { return false }", ""),
    (S + "Ranking.swift", "return lifetime >= .years ? .harvestNowDecryptLater : .quantumVulnerableShortLived", "return lifetime > .years ? .harvestNowDecryptLater : .quantumVulnerableShortLived"),
    (S + "Ranking.swift", "if purpose == .signature { return .quantumVulnerableSignature }", ""),
    (S + "Ranking.swift", "if a.dataLifetime != b.dataLifetime { return a.dataLifetime > b.dataLifetime }", "if a.dataLifetime != b.dataLifetime { return a.dataLifetime < b.dataLifetime }"),
    (S + "Model.swift", "case .unknown: return 4", "case .unknown: return 0"),
    (S + "Scanner.swift", "if !isIdentifier(before) && !isIdentifier(after) { return true }", "if !isIdentifier(before) { return true }"),
    (S + "Scanner.swift", "guard seen.insert(rule.algorithm).inserted else { continue }", ""),
    (S + "CodeLines.swift", "if hashes == 0 && c[i] == \"\\\\\" && at(i + 1) != nil && at(i + 1) != \"\\n\" {", "if false {"),
    (S + "CodeLines.swift", "state = depth == 1 ? .code : .blockComment(depth: depth - 1)", "state = .code"),
    (S + "CodeLines.swift", "} else if c[i] == \"\\n\" && !multiline {", "} else if c[i] == \"\\n\" {"),
    (S + "Loading.swift", "guard !files.isEmpty else { throw LoadError.noSwiftFiles(root.path) }", ""),
    (S + "Loading.swift", "guard full.hasPrefix(prefix) else { throw LoadError.outsideRoot(url.path) }", "guard full.hasPrefix(prefix) else { continue }"),
    (S + "Scanner.swift", "let before: Character? = start > 0 ? chars[start - 1] : nil", "let before: Character? = start > 1 ? chars[start - 1] : nil"),
    (S + "Scanner.swift", "while start + needle.count <= chars.count {", "while start + needle.count < chars.count {"),
    (S + "Verifier.swift", "if !Scanner.containsToken(rule.token, in: evidence) { problems.append(.evidenceTooWeak) }", ""),
    (S + "Verifier.swift", "if squash(evidence) != squash(rawLine) { problems.append(.evidenceTooWeak) }", ""),
    (S + "Verifier.swift", "if scannerKnowsClaim && !lineRules.isEmpty {", "if !lineRules.isEmpty {"),
    (S + "Ranking.swift", "case let (x?, y?) where x != y: return x < y", "case let (x?, y?) where x != y: return x > y"),
    (S + "Ranking.swift", "case (nil, _?): return false", "case (nil, _?): return true"),
    (S + "Ranking.swift", "if (a.line ?? Int.max) != (b.line ?? Int.max) { return (a.line ?? Int.max) < (b.line ?? Int.max) }", "if (a.line ?? Int.max) != (b.line ?? Int.max) { return (a.line ?? Int.max) > (b.line ?? Int.max) }"),
    (S + "Ranking.swift", "return a.id < b.id", "return a.id > b.id"),
    (S + "Verifier.swift", "while start + e.count <= r.count {", "while start + e.count < r.count {"),
    (S + "Verifier.swift", "return squash(raw).contains(squashed) ? .onlyInCommentOrString : .absent", "return .absent"),
    (S + "Verifier.swift", "if (row.lookedAt ?? []).allSatisfy({", "if (row.lookedAt ?? []).contains(where: {"),
    (S + "Verifier.swift", "return RowResult(row: row, trust: problems.isEmpty ? .unconfirmed : .rejected, problems: problems)", "return RowResult(row: row, trust: .unconfirmed, problems: problems)"),
    (S + "CodeLines.swift", "guard k + p.count <= c.count else { return false }", "guard k + p.count < c.count else { return false }"),
    (S + "CodeLines.swift", "func at(_ k: Int) -> Unicode.Scalar? { k < c.count ? c[k] : nil }", "func at(_ k: Int) -> Unicode.Scalar? { k <= c.count ? c[k] : nil }"),
    (S + "Ranking.swift", "if a.priority != b.priority { return a.priority < b.priority }", "if a.priority != b.priority { return a.priority > b.priority }"),
    (S + "Ranking.swift", "case (_?, nil): return true", "case (_?, nil): return false"),
    (S + "Scanner.swift", "guard !needle.isEmpty, chars.count >= needle.count else { return false }", "guard !needle.isEmpty, chars.count > needle.count else { return false }"),
    (S + "Scanner.swift", "let after: Character? = afterIndex < chars.count ? chars[afterIndex] : nil", "let after: Character? = afterIndex < chars.count - 1 ? chars[afterIndex] : nil"),
]


def main() -> int:
    bad = 0
    for path, old, _ in MUTANTS:
        n = (ROOT / path).read_text().count(old)
        if n != 1:
            print(f"BAD pattern ({n} matches) in {path}: {old}")
            bad += 1
    if bad:
        return 1
    killed = 0
    for i, (path, old, new) in enumerate(MUTANTS, 1):
        f = ROOT / path
        original = f.read_text()
        f.write_text(original.replace(old, new, 1))
        try:
            r = subprocess.run(["swift", "test"], cwd=ROOT, capture_output=True, text=True, timeout=600)
            status = "killed" if r.returncode != 0 else "SURVIVED"
        except subprocess.TimeoutExpired:
            status = "SURVIVED (timeout)"
        finally:
            f.write_text(original)
        killed += status == "killed"
        print(f"{i:2} {status}: {path}: {old[:70]}")
    print(f"{killed} of {len(MUTANTS)} mutants killed")
    return 0 if killed == len(MUTANTS) else 1

if __name__ == "__main__":
    sys.exit(main())
