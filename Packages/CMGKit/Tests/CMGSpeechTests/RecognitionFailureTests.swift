@testable import CMGSpeech
import Foundation
import Testing

// How an error of the speech recogniser ends the transcript stream (ADR 0024).

struct RecognitionFailureTests {
    private struct OtherError: Error {}

    @Test func noSpeechEndsTheStreamNormally() {
        let noSpeech = NSError(domain: "kAFAssistantErrorDomain", code: 1110)

        #expect(recognitionFailure(for: noSpeech) == nil)
    }

    @Test(arguments: [
        // Failure during speech recognition.
        ("kAFAssistantErrorDomain", 203),
        // Connection to the speech process was interrupted.
        ("kAFAssistantErrorDomain", 1107),
        // Request is not authorised.
        ("kAFAssistantErrorDomain", 1700),
        // Same code, other domain.
        ("kLSRErrorDomain", 1110),
        // Request was cancelled, when the app did not cancel it.
        ("kLSRErrorDomain", 301),
    ])
    func everyOtherRecogniserErrorFailsTheStream(domain: String, code: Int) throws {
        let error = NSError(domain: domain, code: code)

        let failure = try #require(recognitionFailure(for: error)) as NSError
        #expect(failure.domain == domain)
        #expect(failure.code == code)
    }

    @Test func anErrorOfAnotherKindFailsTheStream() {
        #expect(recognitionFailure(for: OtherError()) is OtherError)
    }
}
