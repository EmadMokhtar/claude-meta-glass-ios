// CMGGateway: the gateway client and the SSE (server-sent events) parser.
//
// `SSEParser.swift` turns the bytes of the answer stream into messages.
// `HTTPGatewayClient.swift` sends the request with URLSession, reads the bytes through the parser,
// and maps the messages to `TurnEvent`s. `GatewayConfiguration` (address and token) lives in CMGCore.
// `KeychainTokenStore.swift` keeps the gateway token in the Keychain. Its protocol, `TokenStore`, lives in CMGCore.
// The contract is api/openapi.yaml in the gateway repository
// (EmadMokhtar/claude-meta-glass-gateway). The gateway changes first, and this client follows.
//
// Import rule: no Apple audio or speech frameworks, and no Meta toolkit.
