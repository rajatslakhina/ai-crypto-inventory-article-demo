import CryptoInventory
import SwiftUI

@main
struct DemoApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView(model: DemoModel.load(), initialScreen: DemoScreen.fromLaunchArguments())
                .onAppear { DemoScreen.markRendered() }
        }
    }
}

enum DemoScreen: String, CaseIterable, Identifiable {
    case check = "Check the inventory"
    case priority = "Fix order"
    var id: String { rawValue }

    /// `-screen priority` opens the second screen (used for screenshots).
    static func fromLaunchArguments() -> DemoScreen {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-screen"), i + 1 < args.count else { return .check }
        return args[i + 1] == "priority" ? .priority : .check
    }

    /// Writes Documents/rendered-<screen> so Scripts/run-on-simulator.sh can
    /// wait for the first frame instead of sleeping for a fixed time.
    static func markRendered() {
        let name = fromLaunchArguments() == .priority ? "priority" : "check"
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? Data().write(to: docs.appendingPathComponent("rendered-\(name)"))
    }
}

/// Runs the library on the sample app sources and the seeded inventory
/// that ship inside the demo bundle.
struct DemoModel {
    let report: VerificationReport?
    let ranked: [RankedItem]
    let error: String?

    static func load() -> DemoModel {
        do {
            guard let root = Bundle.main.url(forResource: "SampleApp", withExtension: nil) else {
                return DemoModel(report: nil, ranked: [], error: "SampleApp folder is missing from the bundle")
            }
            let files = try SourceLoader.swiftFiles(under: root)
            let data = try Data(contentsOf: root.appendingPathComponent("seeded-sample-inventory.json"))
            let report = Verifier.verify(try InventoryLoader.decode(data), against: files)
            return DemoModel(report: report, ranked: Ranking.rank(report), error: nil)
        } catch {
            return DemoModel(report: nil, ranked: [], error: String(describing: error))
        }
    }
}
