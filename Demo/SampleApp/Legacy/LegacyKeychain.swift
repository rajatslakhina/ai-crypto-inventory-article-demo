import Foundation
import Security

/// Old device-binding key, still used to unwrap tokens stored before 2023.
enum LegacyKeychain {
    static func makeDeviceKey() -> SecKey? {
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048
        ]
        var error: Unmanaged<CFError>?
        return SecKeyCreateRandomKey(attributes as CFDictionary, &error)
    }
}
