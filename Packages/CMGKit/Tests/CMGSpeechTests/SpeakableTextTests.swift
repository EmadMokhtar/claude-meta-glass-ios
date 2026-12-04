@testable import CMGSpeech
import Testing

// The speaker skips a sentence with no letter and no digit (ADR 0024).

struct SpeakableTextTests {
    @Test(arguments: ["------------", "***", "...", "?!", "   ", "", "— — —", "\n"])
    func aSentenceWithNoLetterAndNoDigitIsNotSpoken(_ sentence: String) {
        #expect(!isSpeakable(sentence))
    }

    @Test(arguments: ["Hello.", "Yes", "42", "- 5 -", "x", "مرحبا؟", "٣", "Ça va?"])
    func aSentenceWithALetterOrADigitIsSpoken(_ sentence: String) {
        #expect(isSpeakable(sentence))
    }
}
