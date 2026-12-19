import CMGCore
import Testing

struct TurnFailureTests {
    private static let generic = "Something went wrong. Please try again."

    private func sentence(for code: GatewayError.Code) -> String {
        TurnFailure.gateway(GatewayError(code: code, message: "text from the gateway")).spokenSentence
    }

    @Test func unreachableGatewayHasItsOwnSentence() {
        #expect(sentence(for: .unreachable) == "I can't reach the gateway.")
    }

    @Test func unauthorizedMeansTheTokenIsWrong() {
        #expect(sentence(for: .unauthorized) == "The gateway token is wrong. Check it in Settings.")
    }

    @Test func notConfiguredAsksForTheSettings() {
        #expect(sentence(for: .notConfigured) == "Set the gateway address and token in Settings first.")
    }

    @Test func timeoutHasItsOwnSentence() {
        #expect(sentence(for: .timeout) == "The gateway took too long to answer.")
    }

    @Test func busySessionAsksToTryAgain() {
        #expect(sentence(for: .sessionBusy) == "I'm still busy with the last question. Try again in a moment.")
    }

    @Test func overloadedUpstreamAsksToTryAgain() {
        #expect(sentence(for: .upstreamOverloaded) == "Claude is busy right now. Try again in a moment.")
    }

    @Test(arguments: [
        GatewayError.Code.badRequest,
        .payloadTooLarge,
        .upstreamError,
        .invalidResponse,
        .unknown,
    ])
    func everyOtherGatewayCodeSpeaksTheGenericSentence(code: GatewayError.Code) {
        #expect(sentence(for: code) == Self.generic)
    }

    @Test func gatewayMessageIsNeverSpoken() {
        // The message is for logs. It may hold text the user should not hear.
        let failure = TurnFailure.gateway(GatewayError(code: .upstreamError, message: "stack trace here"))
        #expect(!failure.spokenSentence.contains("stack trace"))
    }

    @Test func deniedSpeechRecognitionAsksForTheSettings() {
        #expect(TurnFailure.speechDenied.spokenSentence == "Speech recognition is not allowed. Allow it in Settings.")
    }

    @Test func deniedMicrophoneAsksForTheSettings() {
        #expect(TurnFailure.microphoneDenied.spokenSentence == "The microphone is not allowed. Allow it in Settings.")
    }

    @Test func transcriberFailureSpeaksTheGenericSentence() {
        #expect(TurnFailure.transcriber("recognizer error").spokenSentence == Self.generic)
    }

    @Test func audioFailureSpeaksTheGenericSentence() {
        #expect(TurnFailure.audio("engine error").spokenSentence == Self.generic)
    }

    @Test func unknownRawValueIsNotACode() {
        #expect(GatewayError.Code(rawValue: "no_such_code") == nil)
    }

    @Test func unknownRawCodeMapsToUnknown() {
        #expect(GatewayError(rawCode: "no_such_code", message: "x").code == .unknown)
    }

    @Test func knownRawCodeMapsToItsCode() {
        #expect(GatewayError(rawCode: "session_busy", message: "x").code == .sessionBusy)
        #expect(GatewayError(rawCode: "upstream_overloaded", message: "x").code == .upstreamOverloaded)
        #expect(GatewayError(rawCode: "timeout", message: "x").code == .timeout)
    }

    @Test func rawCodeKeepsTheMessage() {
        #expect(GatewayError(rawCode: "bad_request", message: "text is empty").message == "text is empty")
    }
}
