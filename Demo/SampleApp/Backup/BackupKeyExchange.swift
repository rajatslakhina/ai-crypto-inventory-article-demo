import CryptoKit
import Foundation

/// Derives the key that encrypts a user's cloud backup.
/// Backups are kept for years.
struct BackupKeyExchange {
    let serverPublicKey: P256.KeyAgreement.PublicKey

    func backupKey() throws -> SymmetricKey {
        let ephemeral = P256.KeyAgreement.PrivateKey()
        let secret = try ephemeral.sharedSecretFromKeyAgreement(with: serverPublicKey)
        return secret.hkdfDerivedSymmetricKey(
            using: SHA256.self, salt: Data(), sharedInfo: Data("backup-v1".utf8), outputByteCount: 32)
    }
}
