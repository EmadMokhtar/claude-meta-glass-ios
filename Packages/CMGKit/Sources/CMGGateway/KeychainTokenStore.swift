import CMGCore
import Foundation
import Security

/// A failed Keychain call. `status` is the `OSStatus` (the number code of a system call result) that the Keychain returned.
/// For the meaning of a code, see `SecCopyErrorMessageString` or the list in `SecBase.h`.
public struct KeychainError: Error, Equatable {
    public let status: OSStatus

    public init(status: OSStatus) {
        self.status = status
    }
}

/// Keeps the gateway token in the Keychain, as one generic password item.
///
/// The item has the service `ClaudeMetaGlass` and the account `gateway-token`. It can be read after the
/// first unlock of the phone (`kSecAttrAccessibleAfterFirstUnlock`), so a trigger can use it while the
/// phone is locked. The token never goes into a log, a message or an error.
public struct KeychainTokenStore: TokenStore {
    private static let service = "ClaudeMetaGlass"
    private static let account = "gateway-token"

    public init() {}

    /// Returns the token. Returns nil when there is no token, and also when the Keychain call fails.
    public func load() -> String? {
        var query = identity
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// Saves the token. It updates the item when there is one, and adds one when there is not.
    /// A token that is empty or has only white space deletes the item instead.
    public func save(_ token: String) throws {
        guard !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            try delete()
            return
        }
        let data = Data(token.utf8)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        let updateStatus = SecItemUpdate(identity as CFDictionary, attributes as CFDictionary)
        switch updateStatus {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            let addStatus = SecItemAdd(identity.merging(attributes) { $1 } as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError(status: addStatus)
            }
        default:
            throw KeychainError(status: updateStatus)
        }
    }

    /// Deletes the token. It is not an error when there is none.
    public func delete() throws {
        let status = SecItemDelete(identity as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(status: status)
        }
    }

    /// The attributes that find our item.
    private var identity: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account,
        ]
    }
}
