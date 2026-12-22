import CryptoKit
import Foundation

/// Chat messages use hybrid HPKE.
/// TODO: delete the old P256.KeyAgreement path once 4.x clients are gone.
struct SessionKeys {
    let recipient: XWingMLKEM768X25519.PublicKey

    func sender() throws -> HPKE.Sender {
        try HPKE.Sender(
            recipientKey: recipient,
            ciphersuite: .XWingMLKEM768X25519_SHA256_AES_GCM_256,
            info: Data("chat-v2".utf8))
    }
}
