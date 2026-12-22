# CryptoInventory: check the crypto inventory your coding agent writes

Ask a coding agent where your iOS app uses cryptography and it writes a tidy table in a minute. This repo is the part that decides which rows of that table you can believe.

- **`CryptoInventory`** (Swift package library): reads your Swift sources and the agent's JSON inventory, rejects rows it can disprove, lists the uses the agent left out, and ranks what is left in a fix order.
- **`cbom-check`** (command-line tool in the same package): the same check for CI. Exit code 0 pass, 1 fail, 2 bad input.
- **`Demo.xcodeproj`**: an iPhone app that runs the check on five sample Swift files and a hand-written inventory with one mistake of each kind.

Article: (added after publish)

<img src="Demo/Screenshots/check.png" width="300" alt="The demo app on an iPhone Simulator: FAIL, 3 rows rejected, 3 uses missed. It lists a row cited on the wrong line, a row claiming HMAC-SHA256 where the code uses MD5, and a row that cites a comment, then the uses missing from the inventory."> <img src="Demo/Screenshots/priority.png" width="300" alt="The demo app's fix order: 1 RSA key missed by the agent (harvest now, decrypt later, lifetime unknown), 2 ECDH P-256 backup key (lifetime years), 3 an unconfirmed server-side key wrap, 4 MD5 (broken today), 5 Ed25519 signature.">

## Why

On 30 November 2026 Anthropic published four papers on lattice problems whose results, per [its repository](https://github.com/anthropics/formal-math/tree/main/lattices), "were discovered by an internal research Claude model". The same page says "the algorithms are not practical for the parameter sets of ML-KEM and ML-DSA." On 2 December the NSA told owners of national security systems to [speed up their move to post-quantum cryptography](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662430/nsa-advises-immediate-transition-to-post-quantum-cryptography-to-protect-nation/). Step 1 of its advisory, [*Immediate Actions to Push Toward Post-Quantum*](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF), is "Inventory where cryptography is currently used." That advisory is written for national security systems; this repo borrows only its first step for an app team.

## How it works

1. The agent follows [`Prompts/crypto-inventory.md`](Prompts/crypto-inventory.md) and prints JSON rows: file, line, the code on that line, an algorithm ID from a fixed list, purpose, and how long the protected data must stay secret (`unknown` if the code doesn't say).
2. `Verifier.verify` blanks out comments and string literals and checks each `confirmed` row:
   - the evidence is code on the cited line (not a comment or a string);
   - if a scanner rule matches that line, it names the same algorithm (and the same purpose, where the rule knows it).
3. Every algorithm the scanner finds in a file must be covered by a rule-checked row (see below) for the same file and algorithm. The inventory is kept at one row per algorithm per file.
4. The report fails if any row is rejected, any scanner finding is missed, or the inventory is empty.

```swift
import CryptoInventory

let files = try SourceLoader.swiftFiles(under: repoRoot)
let inventory = try InventoryLoader.decode(Data(contentsOf: cbomURL))
let report = Verifier.verify(inventory, against: files)
print(report.verdict)              // .pass or .fail
let fixOrder = Ranking.rank(report)
```

Rows that pass end in one of three states:

| State | Meaning | What you do |
| --- | --- | --- |
| rule-checked | Evidence is code on that line and a scanner rule agrees | Trust it |
| evidence-only | Evidence is code, but no scanner rule covers that line, so the algorithm is the agent's claim | A person reads it |
| unconfirmed | The agent suspects cryptography it could not see, and says where it looked | A person follows up |

### Fix order

`Ranking.rank` puts items in this order, then by longer lifetime first (`unknown` counts as longest):

1. **Harvest now, decrypt later**: quantum-vulnerable (or unknown) cryptography that is not a signature, protecting data with lifetime `years` or `unknown`.
2. **Broken today**: MD5 and SHA-1.
3. **Quantum-vulnerable, short-lived**: the same, with lifetime `session`, `days` or `months`.
4. **Quantum-vulnerable signatures**: a future forgery matters only while something still trusts the signature.
5. **No change needed**: post-quantum, hybrid or symmetric.

Uses the agent missed have no lifetime, so they rank as `unknown`, which means long-lived. Rejected rows are left out of the ranking; when the scanner has a rule for their code, that code shows up as a missed use instead.

## What happened when I ran it

**Seeded sample** (`Demo/SampleApp/seeded-agent-inventory.json`, written by hand to show each failure): 8 rows, 3 rule-checked, 1 evidence-only, 1 unconfirmed, 3 rejected (wrong line, MD5 claimed as HMAC-SHA256, a comment cited as code), and 3 uses missed (Ed25519, RSA, MD5). Verdict: fail. The RSA key ranks first.

**One live agent run** (recorded in [`Evidence/live-run-1/`](Evidence/live-run-1/)): Claude Code 2.1.351, `--model sonnet` (the run reported `claude-sonnet-5-5`), with its built-in tools limited to Read, Grep and Glob, the only tools it was allowed to use, on a copy of the five sample files. It returned 9 rows; all passed: 6 rule-checked, 2 evidence-only (HMAC-SHA256, and the AES-GCM inside the X-Wing HPKE cipher suite), 1 unconfirmed (it noticed the `TODO` comment about an old P256 path, searched, found no code, and said so). Nothing missed. 8 turns, about 26 seconds; the CLI estimated $2.18.

That is one run on five small files. It shows the loop works; it says nothing about how often an agent gets a large app right.

## How to run it

**The demo app:** clone, open `Demo.xcodeproj`, pick an iPhone Simulator, Build & Run. No other setup. `Scripts/run-on-simulator.sh` does the same headlessly on a new Simulator device, takes both screenshots and deletes the device.

**On your own code:**

```bash
cd your-app
claude -p "$(cat path/to/Prompts/crypto-inventory.md)" --model sonnet \
  --tools "Read,Grep,Glob" --allowedTools "Read,Grep,Glob" \
  --output-format json | jq -r .result > cbom.json
swift run --package-path path/to/ai-crypto-inventory-article-demo \
  cbom-check --root . --inventory cbom.json
```

This is the command from the recorded run, plus `jq` to pull out the JSON. `--tools` limits the session's built-in tools to Read, Grep and Glob, and `--allowedTools` approves only those. The prompt's "report only" line is an instruction; the tool flags are what limit the session. They cover built-in tools only: the recorded run did not use `--strict-mcp-config`, so MCP servers from the local configuration could still load; none were approved. Add `--strict-mcp-config` if you want none loaded.

**As a dependency:**

```swift
.package(url: "https://github.com/rajatslakhina/ai-crypto-inventory-article-demo", from: "1.0.0")
```

## Questions you might have

**Why not just grep?** The grep is in here, as the floor: 22 CryptoKit, CommonCrypto and Security patterns. It can't tell how long data lives, what a `SecKey` is for, or what a binary dependency or your backend does. The agent can reason about those, but its rows aren't trustworthy until something checks them.

**How is this different from a CBOM tool?** Dedicated cryptography-discovery tools scan binaries, network traffic and certificates; use them for that. This checks a specific thing: whether an AI-written inventory of Swift source is consistent with the code, and what it left out.

**What does a pass guarantee?** Only that no row was disproved and nothing the scanner knows was missed. It does not cover Objective-C, C, binary frameworks, server code or configuration; code inside string interpolation is treated as part of the string; evidence-only rows are the agent's claims; and data lifetimes are the agent's reading of the code.

**What does it cost?** The live run above: 8 turns, about 26 seconds, $2.18 as estimated by the CLI. A real app costs more. Run it per module.

**Where does my code go?** To your model provider, as in any agent session. Check your company's data policy before pointing an agent at security-sensitive code.

**Can the agent change crypto code during the run?** Not through its built-in tools with the command above: only Read, Grep and Glob are available and approved. Add a standing rule to your `CLAUDE.md` as well, for example "In a crypto-inventory task, report only; never edit cryptographic code."

**Does it work with other agents or models?** Yes. The checker reads JSON; any agent that follows the prompt can produce it.

## Repo layout

| Path | What it holds |
| --- | --- |
| `Sources/CryptoInventory/` | Lexer, scanner rules, algorithm catalog, verifier, ranking |
| `Sources/cbom-check/` | Command-line tool |
| `Tests/CryptoInventoryTests/` | Swift Testing tests, including the sample results above |
| `Demo/`, `Demo.xcodeproj` | iPhone demo app and the five sample Swift files |
| `Prompts/crypto-inventory.md` | The agent prompt |
| `Evidence/live-run-1/` | The live agent run: inventory, run metadata, checker output |
| `Scripts/` | Simulator run and mutation test |

## Verification

Build, test, mutation and Simulator results for each tagged version are in its [release notes](https://github.com/rajatslakhina/ai-crypto-inventory-article-demo/releases).

## Sources

- Anthropic, [lattices: four papers and a Lean 4 formalization](https://github.com/anthropics/formal-math/tree/main/lattices)
- NSA, [press release, 2 December 2026](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662430/nsa-advises-immediate-transition-to-post-quantum-cryptography-to-protect-nation/) and [*Immediate Actions to Push Toward Post-Quantum*](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF)
- ONCD, NSA and CISA, [joint statement](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662453/joint-statement-from-oncd-nsa-and-cisa-on-recent-advances-in-cryptographic-and/)
- Apple, [Quantum-secure cryptography in Apple operating systems](https://support.apple.com/guide/security/quantum-secure-cryptography-apple-devices-secc7c82e533/web)

## License

MIT. See [LICENSE](LICENSE).
