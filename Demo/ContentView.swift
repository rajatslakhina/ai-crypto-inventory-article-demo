import CryptoInventory
import SwiftUI

struct ContentView: View {
    let model: DemoModel
    @State var screen: DemoScreen

    init(model: DemoModel, initialScreen: DemoScreen) {
        self.model = model
        _screen = State(initialValue: initialScreen)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Screen", selection: $screen) {
                    ForEach(DemoScreen.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)

                if let error = model.error {
                    ContentUnavailableView("Could not load the sample", systemImage: "exclamationmark.triangle",
                                           description: Text(error))
                } else if let report = model.report {
                    switch screen {
                    case .check: CheckList(report: report)
                    case .priority: PriorityList(items: model.ranked)
                    }
                }
            }
            .navigationTitle("Crypto inventory")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private func algorithmName(_ id: String) -> String {
    AlgorithmCatalog.info(for: id)?.name ?? id
}

struct CheckList: View {
    let report: VerificationReport

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(report.verdict == .pass ? "PASS" : "FAIL")
                        .font(.title.bold())
                        .foregroundStyle(report.verdict == .pass ? .green : .red)
                    Text("\(report.count(.rejected)) rows rejected · \(report.missed.count) uses missing")
                        .font(.headline)
                    Text("Hand-written sample inventory with three wrong rows and an omitted RSA key, checked against 5 sample Swift files.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section("Rejected rows") {
                ForEach(report.rows.filter { $0.trust == .rejected }) { result in
                    Row(title: "\(result.id) · \(algorithmName(result.row.algorithm))",
                        detail: ReportText.location(result.row.file, result.row.line),
                        note: result.problems.map(ReportText.describe).joined(separator: "; "),
                        tint: .red)
                }
            }

            Section("In the code, missing from the inventory") {
                ForEach(report.missed, id: \.self) { finding in
                    Row(title: algorithmName(finding.algorithm),
                        detail: ReportText.location(finding.file, finding.line),
                        note: "scanner rule: \(finding.token)",
                        tint: .orange)
                }
            }

            Section("A person must read these") {
                ForEach(report.rows.filter { $0.trust == .evidenceOnly || $0.trust == .unconfirmed }) { result in
                    Row(title: "\(result.id) · \(algorithmName(result.row.algorithm))",
                        detail: result.trust == .unconfirmed
                            ? "unconfirmed: \(result.row.note ?? "")"
                            : ReportText.location(result.row.file, result.row.line),
                        note: result.trust == .unconfirmed
                            ? "looked at: \((result.row.lookedAt ?? []).joined(separator: ", "))"
                            : "whole line is code; no scanner rule confirms the algorithm",
                        tint: .blue)
                }
            }

            Section("Checked against a scanner rule") {
                ForEach(report.rows.filter { $0.trust == .ruleChecked }) { result in
                    Row(title: "\(result.id) · \(algorithmName(result.row.algorithm))",
                        detail: ReportText.location(result.row.file, result.row.line),
                        note: nil, tint: .green)
                }
            }
        }
    }
}

struct PriorityList: View {
    let items: [RankedItem]

    var body: some View {
        List {
            Section {
                Text("Uses missing from the inventory have no lifetime, so they rank as long-lived.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(index + 1)")
                        .font(.headline.monospacedDigit())
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(algorithmName(item.algorithm)).font(.headline)
                        Text(item.file == nil ? "unconfirmed: \(item.note ?? "no location")" : ReportText.location(item.file, item.line))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        Text("\(label(item.priority)) · lifetime \(item.dataLifetime.rawValue)")
                            .font(.caption)
                        Text(source(item.source))
                            .font(.caption2.bold())
                            .foregroundStyle(item.source == .missingFromInventory ? .orange : .secondary)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func label(_ p: Priority) -> String {
        switch p {
        case .harvestNowDecryptLater: return "Harvest now, decrypt later"
        case .classicallyBroken: return "Broken today"
        case .quantumVulnerableShortLived: return "Quantum-vulnerable, short-lived"
        case .quantumVulnerableSignature: return "Quantum-vulnerable signature"
        case .noAction: return "No change needed"
        }
    }

    private func source(_ s: ItemSource) -> String {
        switch s {
        case .ruleChecked: return "inventory row, rule-checked"
        case .evidenceOnly: return "inventory row, read it yourself"
        case .unconfirmed: return "inventory row, unconfirmed"
        case .missingFromInventory: return "MISSING FROM THE INVENTORY"
        }
    }
}

struct Row: View {
    let title: String
    let detail: String
    let note: String?
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.headline).foregroundStyle(tint)
            Text(detail).font(.caption.monospaced())
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 2)
    }
}
