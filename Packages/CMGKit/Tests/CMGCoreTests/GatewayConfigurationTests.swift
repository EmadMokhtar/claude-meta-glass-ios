import CMGCore
import Testing

struct GatewayConfigurationTests {
    /// The address as the user types it, and the base URL the client uses.
    private static let normalisedAddresses: [(String, String)] = [
        // No scheme: `http://` is added. A host with a port must not be read as `scheme:path`.
        ("192.168.1.5:8080", "http://192.168.1.5:8080"),
        ("mac.local:8080", "http://mac.local:8080"),
        ("mac.local", "http://mac.local"),
        // A trailing slash is dropped.
        ("http://mac.local:8080/", "http://mac.local:8080"),
        // A scheme is kept. https is allowed.
        ("https://gateway.example.com", "https://gateway.example.com"),
        // The scheme is written in lower case.
        ("HTTP://mac.local:8080", "http://mac.local:8080"),
        // A path prefix is kept, because a reverse proxy can serve the gateway under a path.
        ("http://mac.local:8080/gw/", "http://mac.local:8080/gw"),
        // Spaces and line breaks around the address are removed.
        ("  mac.local:8080 \n", "http://mac.local:8080"),
        // Only the scheme, the host, the port and the path are kept.
        ("http://user:pass@mac.local:8080/?a=1#top", "http://mac.local:8080"),
        // An IPv6 address keeps its brackets.
        ("[::1]:8080", "http://[::1]:8080"),
    ]

    @Test(arguments: normalisedAddresses)
    func normalisesTheAddress(address: String, expectedBaseURL: String) throws {
        let configuration = try #require(GatewayConfiguration(address: address, token: "t"))
        #expect(configuration.baseURL.absoluteString == expectedBaseURL)
    }

    @Test(arguments: [
        "ftp://x",
        "ws://mac.local:8080",
        "file:///tmp/gateway",
        // No host.
        "",
        "   ",
        "http://",
        "http:///v1",
        // Not a valid address.
        "mac local",
        "http://mac.local:abc",
    ])
    func rejectsAnAddressThatIsNotHttpWithAHost(address: String) {
        #expect(GatewayConfiguration(address: address, token: "t") == nil)
    }

    @Test(arguments: ["", " ", "\n\t "])
    func rejectsAnEmptyToken(token: String) {
        #expect(GatewayConfiguration(address: "mac.local:8080", token: token) == nil)
    }

    @Test func trimsTheToken() throws {
        let configuration = try #require(GatewayConfiguration(address: "mac.local:8080", token: "  secret\n"))
        #expect(configuration.token == "secret")
    }

    @Test func equalConfigurationsAreEqual() {
        let first = GatewayConfiguration(address: "mac.local:8080", token: "t")
        let second = GatewayConfiguration(address: "http://mac.local:8080/", token: "t")
        let other = GatewayConfiguration(address: "mac.local:8080", token: "u")
        #expect(first == second)
        #expect(first != other)
    }
}
