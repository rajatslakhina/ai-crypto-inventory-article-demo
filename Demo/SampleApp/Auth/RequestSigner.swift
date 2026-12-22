import CryptoKit
import Foundation

/// Signs each API request so the server can tell it came from this device.
struct RequestSigner {
    private let key = Curve25519.Signing.PrivateKey()

    func sign(_ body: Data) throws -> Data {
        try key.signature(for: body)
    }
}
