# 0026. Rules for how the gateway stream fails

- Date: 2026-12-04
- Status: Accepted

## Context

`GatewayClient.startTurn(_:)` returns an `AsyncThrowingStream<TurnEvent, any Error>`. An answer can go wrong in many ways:
the app has no address or token, the phone cannot connect, the gateway answers with a status other than 200, the gateway
sends an `error` event, the connection breaks in the middle of the answer, the gateway sends data that is not valid, or
a message never ends. The coordinator needs one clear rule for each case. A cut connection must never look like a
finished answer, and a broken gateway must not be able to fill the memory of the phone.

These rules were made while the client was written, in Task 4 of `docs/superpowers/plans/2026-12-04-milestone-3-voice-loop.md`.
The plan reserved ADR numbers 0020 to 0025 for the later tasks, so the rules are recorded here afterwards.

## Decision

We will use these rules in `HTTPGatewayClient`:

1. **A failure before the first event makes the stream throw a `GatewayError`.**
   - No address or token: `notConfigured`. No request is sent.
   - A response that is not HTTP: `invalid_response`.
   - A status other than 200: the `code` and `message` from the JSON body of the answer. When the body has none,
     401 gives `unauthorized` and every other status gives `invalid_response`. The client reads at most 64 KiB of the body.
   - The turn request waits at most 20 seconds for its next bytes (its `timeoutInterval`). URLSession starts this wait
     again with every byte that arrives. `URLError.timedOut` before the response headers gives `unreachable`: the
     gateway sends its headers at once, so a gateway that sends none in 20 seconds cannot be reached. The user hears
     "I can't reach the gateway."
   - Every other `URLError` gives `unreachable`. Any other error gives `unknown`.
   - `URLError.cancelled` is not a gateway failure: the stream throws `CancellationError`.

   The same mapping applies to a request that fails later, in the middle of the body, with one difference:
   `URLError.timedOut` in the body gives `timeout`. The gateway was reached, and then sent nothing for 20 seconds.
2. **An SSE `error` event becomes `.failed(GatewayError)`, and then the stream ends.** It is not thrown. The gateway
   answered, so the connection worked, and the turn failed. The client stops reading after `.failed`, as after `.done`.
   A code that this app does not know becomes `unknown`.
3. **A stream that ends without `done` or `error` is `invalid_response`.** The body ended, so the client throws
   `GatewayError(.invalidResponse)`. The SSE parser drops a half message at the end of the body, so only a complete
   `done` or `error` counts. Data that is not valid JSON for its event is `invalid_response` too. The coordinator keeps
   the same rule for a stream that ends without a throw and without `done`. The user hears the general sentence
   "Something went wrong. Please try again."
4. **More than 1 MiB (1,048,576 bytes) without a complete message is `invalid_response`.** The client counts the bytes since
   the last complete message and stops reading when the limit is passed.
5. **The request is cancelled when the task that reads the stream is cancelled, or when the stream is released.**
   A `break` out of the `for try await` loop does not cancel it while the caller still holds the stream.
   So the coordinator reads the answer in its own task, and barge-in (the user interrupts the answer) cancels that task.
   It never relies on `break`.

The coordinator treats a thrown `GatewayError` and a `.failed` event the same way: the turn fails with that error, and
the app speaks the sentence of its code (`TurnFailure`). Any other thrown error is spoken with the general sentence.
A cancelled reading task is not a failure: it is barge-in or a stopped turn.

## Consequences

- The coordinator has one failure path for the gateway. It does not care if the failure was thrown or came as an event.
- A cut connection cannot look like a finished answer. When it cuts an answer that is being spoken, the coordinator
  drops the rest of the answer, stops the voice at once, and speaks the error sentence.
- The sentences for `bad_request`, `payload_too_large`, `upstream_error`, `invalid_response` and `unknown` are all the
  general sentence. The user cannot tell them apart by ear. The `GatewayError` keeps the code and the message for debugging.
- The 1 MiB limit is far above a real message, which is a few words. The gateway sends a comment line every 15 seconds on
  a quiet stream. Comment lines are not messages, so they count toward the limit, but 1 MiB of them would take far longer
  than a turn. Tests use a small limit.
- Barge-in needs a task to cancel, so the stream is always read inside a task that the coordinator owns.
- The talk button is off while the app thinks ([ADR 0022](0022-trigger-while-thinking.md)). With the 20-second limit, a
  gateway host that never answers, for example a sleeping Mac or a Wi-Fi that loses the packets, keeps the user waiting
  about 20 seconds in silence, not a minute.
- The 20-second limit is above the gateway's 15-second comment interval, so a quiet stream that works is never cut.
  If the gateway sends its comment line less often, or sends its headers only after the call to Claude, this limit must change too.
- We did not choose these alternatives:
  - Treat a stream that ends without `done` as finished. A cut connection would then look like a good answer.
  - Throw for an `error` event too. The gateway did answer, and the event keeps its own code and message.
  - Keep the default time-out of 60 seconds. The user would wait a minute in silence before the error sentence.
  - Map every time-out to `timeout`. Its sentence, "The gateway took too long to answer.", says that the gateway was
    slow, but before the headers the gateway was not reached at all.
  - Stop the request with `break`. It does not cancel the request while the stream is held, and the events would be
    buffered without a limit.
  - No limit for a message. A broken gateway could fill the memory of the phone.
