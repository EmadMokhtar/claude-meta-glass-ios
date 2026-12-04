// CMGGateway: the gateway client and the SSE (server-sent events) parser.
//
// Milestone 3 adds the code. It uses URLSession byte streams.
// So far: `SSEParser.swift` turns the bytes of the answer stream into messages.
// The client that sends the request and maps the messages to `TurnEvent`s comes next.
// The contract is api/openapi.yaml in the gateway repository
// (EmadMokhtar/claude-meta-glass-gateway). The gateway changes first, and this client follows.
//
// Import rule: no Apple audio or speech frameworks, and no Meta toolkit.
