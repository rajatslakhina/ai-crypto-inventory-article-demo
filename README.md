# CryptoInventory: check the crypto inventory your coding agent writes

A coding agent can list where an iOS codebase uses cryptography in minutes. This repo checks that list against the code.

- **`CryptoInventory`** (Swift package library): reads your Swift sources and an inventory in this repo's JSON format, rejects rows it can disprove, lists every algorithm its 22-pattern scanner finds in a file that the inventory leaves out, and ranks the rest in a fix order.
- **`cbom-check`** (command-line tool in the same package): the same check for CI. Exit code 0 pass, 1 fail, 2 bad input.
- **`Demo.xcodeproj`**: an iPhone app that runs the check on five sample Swift files and a hand-written sample inventory with three wrong rows and an omitted RSA key.

Article: [Your Coding Agent Can Inventory Your iOS App's Cryptography. Make It Cite Every Line.](https://medium.com/@er.rajatlakhina/your-coding-agent-can-inventory-your-ios-apps-cryptography-make-it-cite-every-line-07e1f903b4ad)

<img src="Demo/Screenshots/check.png" width="300" alt="The demo app on an iPhone Simulator: FAIL, 3 rows rejected, 3 uses missing, for a hand-written sample inventory. It lists a row cited on the wrong line, a row claiming SHA-1 where the code uses MD5, and a row that cites a comment."> <img src="Demo/Screenshots/priority.png" width="300" alt="The demo app's fix order: 1 an RSA key missing from the sample inventory (harvest now, decrypt later, lifetime unknown), 2 ECDH P-256 backup key (lifetime years), 3 an unconfirmed server-side key wrap.">

"CBOM" means cryptographic bill of materials. The JSON here is this repo's own format, not CycloneDX.

## Why

On 30 November 2026 Anthropic published four papers on lattice problems whose results, per [its repository](https://github.com/anthropics/formal-math/tree/main/lattices) (first commit 2026-11-30 20:54 UTC), "were discovered by an internal research Claude model." The same page says "the algorithms are not practical for the parameter sets of ML-KEM and ML-DSA." On 2 December the NSA advised owners, operators and vendors of national security systems ["to immediately accelerate the transition to post-quantum cryptography"](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662430/nsa-advises-immediate-transition-to-post-quantum-cryptography-to-protect-nation/). A [joint statement](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662453/joint-statement-from-oncd-nsa-and-cisa-on-recent-advances-in-cryptographic-and/) from ONCD, NSA and CISA gave their "current assessment" that "recent SI advances do not present an immediate and widespread threat to that cryptography" ("that cryptography" being "some cryptography currently in use"; SI is the statement's term for super intelligence). Neither NSA text names Anthropic's papers. Step 1 of the advisory, [*Immediate Actions to Push Toward Post-Quantum*](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF), is "Inventory where cryptography is currently used." That advisory is written for national security systems; this repo borrows only its first step for an app team.

## How it works

1. The agent follows [`Prompts/crypto-inventory.md`](Prompts/crypto-inventory.md) and prints JSON rows: file, line, the code on that line, an algorithm ID from a fixed list, purpose, and how long the protected data must stay secret (`unknown` if the code doesn't say).
2. `Verifier.verify` blanks out comments and string literals and checks each `confirmed` row:
   - the evidence is code on the cited line (not a comment or a string);
   - if the scanner has a rule for the claimed algorithm and a rule matches that line, the rule must name the same algorithm (and the same purpose, where the rule knows it), and the evidence must include the API it matched;
   - a row that no rule confirms must quote the whole line (indentation and runs of spaces are ignored).
3. Every algorithm the scanner finds in a file must be covered by a rule-checked row for the same file and algorithm. The inventory is kept at one row per algorithm per file.
4. The report fails if any row is rejected, any scanner finding is missing from the inventory, or the inventory is empty.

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
| rule-checked | Evidence is code on that line and a scanner rule confirms the algorithm | Algorithm confirmed; lifetime (and a `SecKey`'s purpose) are still the agent's reading |
| evidence-only | The whole line is quoted and holds code, but no scanner rule confirms the algorithm | A person reads it |
| unconfirmed | The agent suspects cryptography it could not see, and says where it looked | A person follows up |

### Fix order

`Ranking.rank` puts items in this order, then by longer lifetime first (`unknown` counts as longest), then file, line and id:

1. **Harvest now, decrypt later**: quantum-vulnerable (or unknown) cryptography that is not a signature, protecting data with lifetime `years` or `unknown`.
2. **Broken today**: MD5 and SHA-1.
3. **Quantum-vulnerable, short-lived**: the same, with lifetime `session`, `days` or `months`.
4. **Quantum-vulnerable signatures**: a future forgery matters only while something still trusts the signature.
5. **No change needed**: post-quantum, hybrid or symmetric.

Scanner findings missing from the inventory have no lifetime, so they rank as `unknown`, which means long-lived. Rejected rows are left out of the ranking; when the scanner has a rule for their code, that code shows up as a missing use instead.

The ranking runs on the agent's lifetimes and, for rules that don't know the purpose (`SecKey` RSA and EC keys), on its stated purpose. The checker can't verify either, so a person should review the order. After the list come the fixes, for example CryptoKit's hybrid X-Wing (ML-KEM-768 + X25519) HPKE cipher suite for new key exchange.

## What happened when I ran it

**Hand-written sample** (`Demo/SampleApp/seeded-sample-inventory.json`): 8 rows, 3 rule-checked, 1 evidence-only, 1 unconfirmed, 3 rejected (wrong line, MD5 claimed as SHA-1, a comment cited as code), and 3 uses missing (Ed25519 and MD5, whose rows were rejected, and the omitted RSA key). Verdict: fail. The RSA key ranks first.

**One live agent run** (recorded in [`Evidence/live-run-1/`](Evidence/live-run-1/)): Claude Code 2.1.351, `--model sonnet` (the run reported `claude-sonnet-5-5`; the alias may point to a newer model when you run it), built-in tools limited to Read, Grep and Glob, on a copy of the five sample files, with the prompt in `Evidence/live-run-1/prompt.md` (the current prompt adds rules for purpose and lifetime on every row, unique ids, whole-line evidence, and the longest lifetime per file). It returned 9 rows; all passed: 6 rule-checked, 2 evidence-only (HMAC-SHA256, and the AES-GCM inside the X-Wing HPKE cipher suite name), 1 unconfirmed (it noticed the `TODO` comment about an old P256 path, searched, found no code, and said so). Nothing missing. `cbom.json` there is the run's `result` field exactly as `jq -r .result` prints it.

That is one run on five small files. It shows the loop works; it says nothing about how often an agent gets a large app right.

## How to run it

**The demo app:** clone, open `Demo.xcodeproj`, pick an iPhone Simulator, Build & Run. No other setup. `Scripts/run-on-simulator.sh` builds, launches each screen on a new Simulator device, waits for the app to report its first frame, takes both screenshots and deletes the device.

**On your own code:** run the agent in the folder you want inventoried, and point `--root` at the same folder, so paths match and nothing extra (such as vendored `Pods` you didn't ask about) is scanned. Keep the inventory file outside that folder.

```bash
cd your-app/Sources
out="$(mktemp)"
claude -p "$(cat path/to/Prompts/crypto-inventory.md)" --model sonnet \
  --tools "Read,Grep,Glob" --allowedTools "Read,Grep,Glob" \
  --restricted --strict-mcp-config \
  --output-format json < /dev/null | jq -r .result > "$out"
mv "$out" ../crypto-inventory.json
swift run --package-path path/to/ai-crypto-inventory-article-demo \
  cbom-check --root . --inventory ../crypto-inventory.json
```

The inventory lives in the parent folder, so a later run never sees an old or half-written copy among the files it scans (and `--restricted` confines its file tools to `Sources`; in my test it blocked a Read of `/etc/hosts`).

- `--tools` limits the session's built-in tools to Read, Grep and Glob, and `--allowedTools` approves only those. The prompt's "report only" line is an instruction; the flags are what limit the session.
- `--restricted` confines the file tools to the working directory (and removes the tools that run commands). Without it, reads are not limited to the folder you start in: with the same flags minus `--restricted`, a test prompt read `/etc/hosts`; with `--restricted` the read was denied. The recorded run did not use it.
- `--strict-mcp-config` loads no MCP servers. The recorded run did not pass it either, so MCP servers from my local configuration could load there (none were approved). I checked these flags with short test prompts on Claude Code 2.1.351, and ran the command above once end to end with `--model haiku` (`Evidence/command-check/`: 9 rows, pass). The recorded inventory the article reports came from the command in `Evidence/live-run-1/run.json`.
- **Secrets:** an agent looking for cryptography will open key files and config it finds (`.p12`, `.pem`, `.env`, service plists), and what it reads goes to your model provider and can end up in the `note` and `lookedAt` text of the inventory file. Use `--restricted`, run it in a container or VM that holds only the checkout, and read those fields before you commit the file. `cbom-check` prints `note` and `lookedAt` too, so they also appear in CI logs.
- **Untrusted input:** the code being scanned is input to the agent; a comment in vendored code can try to steer it. The checker catches rows the code contradicts, not a quietly short inventory outside the 22 patterns.

**If a file shows an evidence-only row and a missing use for the same algorithm,** the row cites a call site (such as `try key.signature(for: body)`), which no scanner rule matches. Cite the line that names the type or constant instead (such as `Curve25519.Signing.PrivateKey()` or `kSecAttrKeyTypeRSA`).

**In CI:** commit `crypto-inventory.json` and run the `swift run --package-path ... cbom-check` line above. Rows cite line numbers and, as the prompt asks, quote the whole line, so most edits that change or move a cited line fail the check. An edit that only adds text around the quoted code of a rule-checked row (a modifier, a trailing call or comment) does not, and a row that quotes only part of the line fails only when that part changes. The check also fails when a scanner-known algorithm appears in a file where the inventory has no rule-checked row for it. A new use of an algorithm the file's row already covers does not fail it, and nor does new cryptography outside the 22 patterns; re-run the agent after crypto changes.

**As a dependency:**

```swift
.package(url: "https://github.com/rajatslakhina/ai-crypto-inventory-article-demo", from: "1.0.0"),
// in your target:
.product(name: "CryptoInventory", package: "ai-crypto-inventory-article-demo")
```

## Questions you might have

**Why not just grep?** The scanner is grep with a lexer: 22 CryptoKit, CommonCrypto and Security patterns. Lifetimes, a `SecKey`'s purpose, binary dependencies and backend key services are beyond it; those need the agent's reading, which the checker then holds against the code.

**How is this different from a CBOM tool?** Dedicated cryptography-discovery tools scan binaries, network traffic and certificates; use them for that. This checks one thing: whether an AI-written inventory of Swift source agrees with the code, and what it left out that the scanner can see.

**What does a pass guarantee?** Only that no row was disproved and nothing the scanner knows is missing. Not covered: Objective-C, C, binary frameworks, server code and configuration; Swift APIs outside the 22 patterns, such as `CCCrypt`, `CCHmac`, `SecKeyAlgorithm` constants, `kSecAttrKeyTypeEC`, HPKE cipher-suite constants (`.P256_SHA256_AES_GCM_256` and the like, since `_` counts as part of an identifier) and certificate pinning code; code inside string interpolation, which is treated as part of the string; and Swift files in hidden folders, which the loader skips. Evidence-only rows are the agent's claims, and data lifetimes and a `SecKey`'s purpose are the agent's reading.

**What does it cost?** The recorded run: 8 turns, about 26 seconds, $2.18 as estimated by the CLI. Most of that, I believe, was context rather than the five files: 515,133 tokens written to cache and 992,810 read across the turns, against 2,478 output tokens (`Evidence/live-run-1/run.json` has the breakdown). That run loaded my full local setup; a one-line Haiku test with `--strict-mcp-config` started with about 29,000 context tokens. Running per module keeps each session's code context small, but each session pays the fixed setup context again.

**Where does my code go?** To your model provider, as in any agent session, including anything the agent opens while looking. See "Secrets" above.

**Can the agent change crypto code during the run?** Not through its built-in tools with the command above: only Read, Grep and Glob are available and approved. Add a standing rule to your `CLAUDE.md` as well, for example "In a crypto-inventory task, report only; never edit cryptographic code."

**Has it been run on a real app?** Not yet. The recorded run is on the five sample files in this repo.

**Does it work with other agents or models?** Yes. The checker reads JSON; any agent that follows the prompt can produce it.

## Repo layout

| Path | What it holds |
| --- | --- |
| `Sources/CryptoInventory/` | Lexer, scanner rules, algorithm catalog, verifier, ranking |
| `Sources/cbom-check/` | Command-line tool |
| `Tests/CryptoInventoryTests/` | Swift Testing tests, including the sample results above |
| `Demo/`, `Demo.xcodeproj` | iPhone demo app, the five sample Swift files and the hand-written sample inventory |
| `Prompts/crypto-inventory.md` | The agent prompt |
| `Evidence/live-run-1/` | The recorded live agent run: prompt used, inventory, run metadata, checker output |
| `Evidence/command-check/` | One end-to-end check of the README command, with Haiku |
| `Scripts/` | Simulator run and mutation test |
| `Docs/images/` | The article's header, diagram and Simulator images |

## Verification

Build, test, mutation and Simulator results for each tagged version are in its [release notes](https://github.com/rajatslakhina/ai-crypto-inventory-article-demo/releases).

## Sources

- Anthropic, [lattices: four papers and a Lean 4 formalization](https://github.com/anthropics/formal-math/tree/main/lattices)
- NSA, [press release, 2 December 2026](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662430/nsa-advises-immediate-transition-to-post-quantum-cryptography-to-protect-nation/) and [*Immediate Actions to Push Toward Post-Quantum*](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF)
- ONCD, NSA and CISA, [joint statement](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662453/joint-statement-from-oncd-nsa-and-cisa-on-recent-advances-in-cryptographic-and/)
- Apple, [Quantum-secure cryptography in Apple operating systems](https://support.apple.com/guide/security/quantum-secure-cryptography-apple-devices-secc7c82e533/web) and [Prepare your network for quantum-secure encryption in TLS](https://support.apple.com/en-us/122756)

## License

MIT. See [LICENSE](LICENSE).
