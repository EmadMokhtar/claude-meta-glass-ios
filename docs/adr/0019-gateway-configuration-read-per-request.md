# 0019. The gateway client reads its configuration on every request

- Date: 2026-12-04
- Status: Accepted

## Context

The app needs the address and the token of the gateway to send a question. The user types both in Settings
(Milestone 3), and the token is stored in the Keychain only (`CLAUDE.md`: the app stores only the gateway token, in the Keychain).

A client could take the address and the token once, in its initializer, and keep them. Then a change in Settings
would reach the client only when the app creates a new client. The token would also sit in the memory of
a long-lived object for as long as the app runs.

The user types the address by hand. People write `192.168.1.5:8080`, `http://mac.local:8080/` or paste a space or a line
break with the token. A host with a port and no scheme is a trap: `URLComponents` reads `mac.local:8080` as the scheme
`mac.local` and the path `8080`.

## Decision

We will make `HTTPGatewayClient` take a closure, `@Sendable () -> GatewayConfiguration?`, and call it at the start of
every request: `startTurn(_:)` and `checkHealth()`. The client stores the closure, never the token. The token is a local
value of the request function and is gone when the request has built its `Authorization` header. A change in Settings
applies to the next request. A turn that is already running keeps the configuration it started with.

The closure returns nil when the user has not set the gateway up. `startTurn(_:)` then throws
`GatewayError(.notConfigured)` through the stream, and `checkHealth()` returns false. No request is sent.

We will create a `GatewayConfiguration` only through `init?(address:token:)` in `CMGCore`, which cleans up the text of
the Settings fields:

1. White space and line breaks at the start and the end of the address and the token are removed.
2. An address without `://` gets `http://` in front. We look for `://` and do not trust the scheme that `URLComponents`
   finds, because of the `mac.local:8080` trap above.
3. Only the scheme, the host, the port and the path are kept. A user name, a password, a query and a fragment are dropped,
   so that adding `/v1/turns` always gives a valid URL. The scheme is written in lower case.
4. A `/` at the end of the path is dropped. A path in the middle is kept, for a gateway behind a reverse proxy.
5. The result is nil for an empty token, for an address with no host, and for a scheme other than `http` or `https`.

`GET /healthz` is sent without the token, because the contract says that this endpoint needs no authentication.

## Consequences

- The Settings screen needs no way to tell the client that something changed. The closure reads the Keychain and
  the stored address each time. The closure runs on the task that sends the request, so it must be
  quick and safe to call from any thread.
- A turn reads the configuration once, so the address and the token cannot change in the middle of a turn.
- The tests give the client a closure with a lock-protected value, and check that the second request carries the new token.
- `http` is allowed, because the first gateway runs on the Mac in the local network. iOS blocks plain `http` to other hosts
  unless the app allows it (`NSAllowsLocalNetworking`); that key is part of the Settings task, not of this one.
- We did not choose these alternatives:
  - A client that stores the configuration and has a setter. It needs a lock or an actor, and Settings must remember to call it.
  - A `ConfigurationProvider` protocol. A closure does the same with less code, and a test can write one in a line.
  - Rejecting an address with a query or a user name. Dropping them is friendlier and cannot cause a wrong request.
