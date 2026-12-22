import CryptoKit
import Foundation

/// Encrypts documents at rest and names cached thumbnails.
struct LocalVault {
    let key: SymmetricKey

    func seal(_ document: Data) throws -> Data {
        let box = try AES.GCM.seal(document, using: key)
        return box.combined ?? Data()
    }

    func cacheName(for url: URL) -> String {
        let digest = Insecure.MD5.hash(data: Data(url.absoluteString.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    func tag(_ data: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: data, using: key))
    }
}
