# 0025. Add the local network key in Milestone 3

- Date: 2026-12-04
- Status: Accepted

## Context

The "Info.plist and capabilities" table in `docs/PLAN.md` lists `NSLocalNetworkUsageDescription` (with `NSBonjourServices`) under the
camera phase, because the camera stream over Wi-Fi needs it. The voice phase of the table lists only
`NSAppTransportSecurity` with `NSAllowsLocalNetworking`, for a plain `http://` gateway on the local network.

But the voice loop of Milestone 3 already talks to the gateway on the local network: the install guide in the plan sets the
address to `http://<the Mac's address>:8080`. From iOS 14 on, an app that connects to a device on the local network triggers a
privacy question ("Local Network"). Without `NSLocalNetworkUsageDescription`, iOS shows a general text, and the user
cannot tell why the app asks. The plan's own key table would make the first hardware test of Milestone 3 show that
unexplained question.

The plan also says that `NSAllowsLocalNetworking` is for development only. A gateway on the home network has no HTTPS
certificate, and without this key App Transport Security (the iOS rule that blocks plain `http://`) stops the request.

## Decision

We will add `NSLocalNetworkUsageDescription` in Milestone 3, not in the camera phase. The text is: "Claude Meta Glass talks to
your gateway on the local network."

We will add `NSAppTransportSecurity` with `NSAllowsLocalNetworking` = true in Milestone 3, as the plan says for the voice phase.
It allows plain `http://` only for local network addresses (an IP address or a `.local` name). Every other address still needs HTTPS.
The key is for development only.

We will add `NSSpeechRecognitionUsageDescription` in Milestone 3, as the plan says. The text says that the app turns what the
user says through the glasses into text on the phone.

We will not add `NSBonjourServices` now. The app reaches the gateway by its address, so it does not browse for services. The key
comes with the camera phase.

## Consequences

- The first hardware test of the voice loop shows an explained "Local Network" question. The user must allow it, or the
  app cannot reach the gateway.
- The camera phase (Milestone 5) does not need to add `NSLocalNetworkUsageDescription` again. It adds `NSBonjourServices`.
- `NSAllowsLocalNetworking` must be removed, or the gateway must move to an HTTPS address, before the app goes anywhere
  beyond the developer's own phone. A gateway with a public HTTPS address (needed for the Wi-Fi camera path, see "Why the
  gateway must be public" in the plan) does not need the key.
- We did not choose these alternatives:
  - Wait for the camera phase. The first voice test would show the unexplained question.
  - `NSAllowsArbitraryLoads`. It turns off App Transport Security for every address, which is far more than a gateway on the
    local network needs.
