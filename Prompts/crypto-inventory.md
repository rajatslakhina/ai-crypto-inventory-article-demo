You are building a cryptographic inventory of the Swift code in this folder. Report only: do not create, edit or delete any file, and do not change any code.

For every place the code uses cryptography, write one row per algorithm per file. Print only this JSON, with nothing before or after it:

{"rows":[{"id":"C1","file":"<path relative to this folder>","line":<1-based line number>,"evidence":"<code from that line, copied exactly>","algorithm":"<an ID from the list below>","purpose":"keyEstablishment|signature|encryption|hashing|authentication","dataLifetime":"session|days|months|years|unknown","status":"confirmed"}]}

Algorithm IDs: ecdh-p256, ecdh-p384, ecdh-p521, x25519, ecdsa-p256, ecdsa-p384, ecdsa-p521, ed25519, rsa, ecc-seckey, ml-kem-768, ml-kem-1024, x-wing, ml-dsa-65, ml-dsa-87, aes-gcm, chacha20-poly1305, aes-keywrap, hmac-sha256, md5, sha1, unknown.

Rules:
- Cite a line where the evidence is code, not a comment or a string literal.
- dataLifetime is how long the protected data must stay secret (or, for a signature, stay trusted). Use what the code or its comments say. If nothing says, write "unknown". Do not guess.
- If you suspect cryptography you cannot see (a binary dependency, a server, a config file), add a row with "status":"unconfirmed", "algorithm":"unknown" unless you know it, "lookedAt": [the places you searched], and a "note".
- Never use an ID outside the list. If nothing fits, make the row unconfirmed with "algorithm":"unknown" and explain in "note".
- Every row needs "purpose" and "dataLifetime", unconfirmed rows included. Give every row a different "id".
- For "evidence", copy the whole line.
- One row per algorithm per file: if a file uses an algorithm on several lines, cite one line and give the longest lifetime that applies anywhere in that file.
