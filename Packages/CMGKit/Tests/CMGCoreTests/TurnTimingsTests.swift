import CMGCore
import Testing

struct TurnTimingsTests {
    @Test func startsWithNoMeasurements() {
        let timings = TurnTimings()
        #expect(timings.endOfSpeech == nil)
        #expect(timings.firstText == nil)
        #expect(timings.firstSound == nil)
        #expect(timings.speechToFirstSound == nil)
        #expect(timings.speechToFirstText == nil)
        #expect(timings.firstTextToFirstSound == nil)
    }

    @Test func speechToFirstSoundIsTheDifference() {
        let timings = TurnTimings(endOfSpeech: .milliseconds(1_200), firstText: .milliseconds(1_900), firstSound: .milliseconds(2_100))
        #expect(timings.speechToFirstSound == .milliseconds(900))
    }

    @Test func speechToFirstSoundNeedsTheEndOfSpeech() {
        let timings = TurnTimings(firstSound: .seconds(2))
        #expect(timings.speechToFirstSound == nil)
    }

    @Test func speechToFirstSoundNeedsTheFirstSound() {
        let timings = TurnTimings(endOfSpeech: .seconds(1), firstText: .seconds(2))
        #expect(timings.speechToFirstSound == nil)
    }

    @Test func speechToFirstSoundFollowsLaterChanges() {
        var timings = TurnTimings(endOfSpeech: .seconds(1))
        timings.firstSound = .milliseconds(1_500)
        #expect(timings.speechToFirstSound == .milliseconds(500))
    }

    @Test func speechToFirstTextIsTheDifference() {
        let timings = TurnTimings(endOfSpeech: .milliseconds(1_200), firstText: .milliseconds(1_900), firstSound: .milliseconds(2_100))
        #expect(timings.speechToFirstText == .milliseconds(700))
    }

    @Test func speechToFirstTextNeedsBothTimes() {
        #expect(TurnTimings(endOfSpeech: .seconds(1)).speechToFirstText == nil)
        #expect(TurnTimings(firstText: .seconds(2)).speechToFirstText == nil)
    }

    @Test func firstTextToFirstSoundIsTheDifference() {
        let timings = TurnTimings(endOfSpeech: .milliseconds(1_200), firstText: .milliseconds(1_900), firstSound: .milliseconds(2_100))
        #expect(timings.firstTextToFirstSound == .milliseconds(200))
    }

    @Test func firstTextToFirstSoundNeedsBothTimes() {
        #expect(TurnTimings(firstText: .seconds(2)).firstTextToFirstSound == nil)
        #expect(TurnTimings(firstSound: .seconds(2)).firstTextToFirstSound == nil)
    }
}
