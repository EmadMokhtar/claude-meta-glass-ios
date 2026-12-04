import CMGCore
import Foundation

/// A token store that keeps the token in memory. Tests use it in place of the Keychain.
final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    // The lock makes it safe to call from any thread, as the `TokenStore` protocol requires.
    private let lock = NSLock()
    private var token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func load() -> String? {
        lock.withLock { token }
    }

    func save(_ token: String) throws {
        lock.withLock { self.token = token }
    }

    func delete() throws {
        lock.withLock { token = nil }
    }
}
