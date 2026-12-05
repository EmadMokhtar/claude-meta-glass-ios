// The data that goes to the gateway and comes back from it. The names follow the
// gateway's API contract (`api/openapi.yaml` in the gateway repository).

/// One question for the gateway. It becomes the JSON body of `POST /v1/turns`.
public struct TurnRequest: Sendable, Equatable, Encodable {
    /// The conversation. The gateway keeps the history, the app keeps only this ID.
    public let sessionID: String
    /// What the user said, as text.
    public let text: String
    /// The language of the text, for example `en-US`.
    public let locale: String

    public init(sessionID: String, text: String, locale: String) {
        self.sessionID = sessionID
        self.text = text
        self.locale = locale
    }

    private enum CodingKeys: String, CodingKey {
        case sessionID = "session_id"
        case text
        case locale
    }
}

/// The numbers the gateway sends when an answer is complete.
public struct TurnSummary: Sendable, Equatable {
    /// Why Claude stopped, for example `end_turn`.
    public let stopReason: String
    /// The time until the first text from Claude. It is nil when no text came.
    public let firstTokenMilliseconds: Int?
    /// The time of the whole call to Claude.
    public let totalMilliseconds: Int

    public init(stopReason: String, firstTokenMilliseconds: Int?, totalMilliseconds: Int) {
        self.stopReason = stopReason
        self.firstTokenMilliseconds = firstTokenMilliseconds
        self.totalMilliseconds = totalMilliseconds
    }
}

/// One event of the answer stream.
public enum TurnEvent: Sendable, Equatable {
    /// The gateway accepted the question and gave the turn an ID.
    case turnStarted(id: String)
    /// A piece of the answer text.
    case delta(String)
    /// The answer is complete.
    case done(TurnSummary)
    /// The gateway or Claude failed during the turn.
    case failed(GatewayError)
}

/// An error from the gateway, or a failure to reach it.
public struct GatewayError: Error, Sendable, Equatable {
    /// The error codes of the gateway contract, plus the ones the app finds itself.
    public enum Code: String, Sendable {
        case unauthorized
        case badRequest = "bad_request"
        case payloadTooLarge = "payload_too_large"
        case sessionBusy = "session_busy"
        case upstreamOverloaded = "upstream_overloaded"
        case upstreamError = "upstream_error"
        case timeout
        /// The app found it: the phone cannot reach the gateway.
        case unreachable
        /// The app found it: there is no gateway address or token yet.
        case notConfigured = "not_configured"
        /// The app found it: the answer of the gateway is not valid.
        case invalidResponse = "invalid_response"
        /// A code this app version does not know.
        case unknown
    }

    public let code: Code
    /// A text for logs and the screen. The app never speaks it.
    public let message: String

    public init(code: Code, message: String) {
        self.code = code
        self.message = message
    }

    /// Reads the code as the gateway writes it, for example `session_busy`.
    /// A string that is not a known code becomes `.unknown`, so a newer gateway does not break the app.
    public init(rawCode: String, message: String) {
        self.init(code: Code(rawValue: rawCode) ?? .unknown, message: message)
    }
}
