@testable import CMGSpeech
import Testing

// The bookkeeping must keep the `Speaker` contract in CMGCore (VoiceInterfaces.swift).
// A waiter here is a plain name. The real speaker uses a continuation.

struct SpeakerBookkeepingTests {
    // MARK: Waits

    @Test func aWaitWithNothingQueuedReturnsAtOnce() {
        var bookkeeping = SpeakerBookkeeping<String>()

        #expect(bookkeeping.wait("wait") == ["wait"])
    }

    @Test func aWaitReturnsWhenEverySentenceHasFinished() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let first = bookkeeping.enqueue()
        let second = bookkeeping.enqueue()

        #expect(bookkeeping.wait("wait") == [])
        #expect(bookkeeping.end(first) == [])
        #expect(bookkeeping.end(second) == ["wait"])
    }

    @Test func sentencesMayEndInAnyOrder() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let first = bookkeeping.enqueue()
        let second = bookkeeping.enqueue()

        #expect(bookkeeping.wait("wait") == [])
        #expect(bookkeeping.end(second) == [])
        #expect(bookkeeping.end(first) == ["wait"])
    }

    @Test func aWaitDoesNotWaitForSentencesQueuedAfterIt() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let first = bookkeeping.enqueue()
        #expect(bookkeeping.wait("wait") == [])
        _ = bookkeeping.enqueue()

        #expect(bookkeeping.end(first) == ["wait"])
    }

    @Test func eachWaitReturnsWhenItsOwnSentencesHaveFinished() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let first = bookkeeping.enqueue()
        #expect(bookkeeping.wait("early") == [])
        let second = bookkeeping.enqueue()
        #expect(bookkeeping.wait("late") == [])

        #expect(bookkeeping.end(first) == ["early"])
        #expect(bookkeeping.end(second) == ["late"])
    }

    @Test func aSentenceThatEndsTwiceCountsOnce() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let first = bookkeeping.enqueue()
        let second = bookkeeping.enqueue()
        #expect(bookkeeping.wait("wait") == [])

        #expect(bookkeeping.end(first) == [])
        #expect(bookkeeping.end(first) == [])
        #expect(bookkeeping.end(second) == ["wait"])
    }

    // MARK: stop()

    @Test func stopEndsEveryWaitThatRuns() {
        var bookkeeping = SpeakerBookkeeping<String>()
        _ = bookkeeping.enqueue()
        #expect(bookkeeping.wait("first") == [])
        #expect(bookkeeping.wait("second") == [])

        #expect(bookkeeping.stop() == ["first", "second"])
    }

    @Test func stopWithNoWaitReturnsNothing() {
        var bookkeeping = SpeakerBookkeeping<String>()
        _ = bookkeeping.enqueue()

        #expect(bookkeeping.stop() == [])
    }

    @Test func aWaitAfterStopWithNothingQueuedReturnsAtOnce() {
        var bookkeeping = SpeakerBookkeeping<String>()
        _ = bookkeeping.enqueue()
        _ = bookkeeping.stop()

        #expect(bookkeeping.wait("wait") == ["wait"])
    }

    @Test func aWaitAfterStopWaitsForTheSentencesQueuedAfterIt() {
        var bookkeeping = SpeakerBookkeeping<String>()
        _ = bookkeeping.enqueue()
        _ = bookkeeping.stop()
        let next = bookkeeping.enqueue()

        #expect(bookkeeping.wait("wait") == [])
        #expect(bookkeeping.end(next) == ["wait"])
    }

    @Test func aStoppedSentenceNeverEndsALaterWait() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let stopped = bookkeeping.enqueue()
        _ = bookkeeping.stop()
        let next = bookkeeping.enqueue()
        #expect(bookkeeping.wait("wait") == [])

        // The late finish or cancel callback of the stopped sentence.
        #expect(bookkeeping.end(stopped) == [])
        #expect(bookkeeping.end(next) == ["wait"])
    }

    @Test func aStoppedSentenceThatEndsLateDoesNotMakeAWaitReturnEarly() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let stopped = bookkeeping.enqueue()
        _ = bookkeeping.stop()
        _ = bookkeeping.enqueue()
        #expect(bookkeeping.wait("wait") == [])

        #expect(bookkeeping.end(stopped) == [])
    }

    // MARK: Start of a sentence

    @Test func aQueuedSentenceReportsItsStart() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let sentence = bookkeeping.enqueue()

        #expect(bookkeeping.shouldReportStart(of: sentence))
    }

    @Test func aStoppedSentenceNeverReportsItsStart() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let stopped = bookkeeping.enqueue()
        _ = bookkeeping.stop()

        #expect(!bookkeeping.shouldReportStart(of: stopped))
    }

    @Test func aLateStartOfAStoppedSentenceIsDroppedWhileANewSentenceCounts() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let stopped = bookkeeping.enqueue()
        _ = bookkeeping.stop()
        let next = bookkeeping.enqueue()

        #expect(!bookkeeping.shouldReportStart(of: stopped))
        #expect(bookkeeping.shouldReportStart(of: next))
    }

    @Test func aFinishedSentenceDoesNotReportAStart() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let sentence = bookkeeping.enqueue()
        _ = bookkeeping.end(sentence)

        #expect(!bookkeeping.shouldReportStart(of: sentence))
    }

    // MARK: IDs

    @Test func everySentenceGetsItsOwnID() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let first = bookkeeping.enqueue()
        _ = bookkeeping.stop()
        let second = bookkeeping.enqueue()
        let third = bookkeeping.enqueue()

        #expect(Set([first, second, third]).count == 3)
    }

    @Test func stopStartsANewGeneration() {
        var bookkeeping = SpeakerBookkeeping<String>()
        let before = bookkeeping.enqueue()
        _ = bookkeeping.stop()
        let after = bookkeeping.enqueue()

        #expect(before.generation < after.generation)
        #expect(bookkeeping.generation == after.generation)
    }
}
