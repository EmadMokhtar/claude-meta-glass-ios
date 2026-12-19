import AVFAudio
@testable import CMGSpeech
import Testing

/// The part of `SystemSpeaker` that needs no sound. `SpeakerBookkeepingTests` has the rules of the queue.
@MainActor
struct SystemSpeakerTests {
    /// After a restart of the audio services of iOS, the old synthesiser is dead.
    @Test func rebuildingMakesANewSynthesiserThatIsSetUpTheSameWay() {
        let speaker = SystemSpeaker(locale: { "en-US" })
        let old = speaker.synthesizer

        speaker.rebuild()

        #expect(speaker.synthesizer !== old)
        #expect(speaker.synthesizer.usesApplicationAudioSession)
        #expect(speaker.synthesizer.delegate != nil)
        #expect(speaker.synthesizer.delegate === old.delegate)
    }
}
