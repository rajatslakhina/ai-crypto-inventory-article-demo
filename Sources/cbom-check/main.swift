import CryptoInventory
import Foundation

// Usage: cbom-check --root <source folder> --inventory <agent's cbom.json>
// Exit codes: 0 pass, 1 fail, 2 bad input (fails closed).

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}

var root: String?
var inventoryPath: String?
var args = CommandLine.arguments.dropFirst()
while let arg = args.popFirst() {
    switch arg {
    case "--root": root = args.popFirst()
    case "--inventory": inventoryPath = args.popFirst()
    default: fail("unknown argument: \(arg)\nusage: cbom-check --root <dir> --inventory <cbom.json>")
    }
}
guard let root, let inventoryPath else {
    fail("usage: cbom-check --root <dir> --inventory <cbom.json>")
}

let files: [SourceFile]
let inventory: Inventory
do {
    files = try SourceLoader.swiftFiles(under: URL(fileURLWithPath: root))
    let data = try Data(contentsOf: URL(fileURLWithPath: inventoryPath))
    guard !data.isEmpty else { fail("inventory file is empty: \(inventoryPath)") }
    inventory = try InventoryLoader.decode(data)
} catch {
    fail("cannot read input: \(error)")
}

let report = Verifier.verify(inventory, against: files)
for line in ReportText.lines(report) { print(line) }
exit(report.verdict == .pass ? 0 : 1)
