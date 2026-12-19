import Foundation

/// Where the gateway is, and the token that opens it. The Settings screen creates it from what the user typed.
///
/// Do not keep a value of this type for long. The gateway client asks for a fresh one on every request
/// (ADR 0019), so a change in Settings applies at once, and the token is not copied into long-lived state.
public struct GatewayConfiguration: Sendable, Equatable {
    /// The address of the gateway, with no trailing `/`. The scheme is `http` or `https`.
    /// For example `http://192.168.1.5:8080`. The client adds paths such as `/v1/turns` to it.
    public let baseURL: URL
    /// The bearer token of the gateway. It has no white space at its start or end, and it is not empty.
    public let token: String

    /// Cleans up the text of the Settings fields. Returns nil when the result cannot work.
    ///
    /// The rules:
    /// - White space and line breaks at the start and the end of the address and the token are removed.
    /// - An address without `://` gets `http://` in front, so `192.168.1.5:8080` works.
    /// - Only the scheme, the host, the port and the path are kept. A user name, a query and a fragment are dropped.
    ///   A `/` at the end of the path is dropped. A path in the middle is kept, for a gateway behind a reverse proxy.
    /// - The result is nil for an empty token, for an address with no host, and for a scheme other than `http` or `https`.
    public init?(address: String, token: String) {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            return nil
        }
        var address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        // A host with a port, such as `mac.local:8080`, reads as the scheme `mac.local` and the path `8080`.
        // So we look for `://` and do not trust the scheme that URLComponents finds.
        if !address.contains("://") {
            address = "http://" + address
        }
        guard var components = URLComponents(string: address),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty
        else {
            return nil
        }
        components.scheme = scheme
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        while components.path.hasSuffix("/") {
            components.path.removeLast()
        }
        guard let url = components.url else {
            return nil
        }
        self.baseURL = url
        self.token = token
    }
}
