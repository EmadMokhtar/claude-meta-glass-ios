import AVFAudio
@testable import CMGAudio
import Testing

struct RecordingStoreTests {
    private func buffer(frames: AVAudioFrameCount) throws -> AVAudioPCMBuffer {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: max(frames, 1)))
        buffer.frameLength = frames
        return buffer
    }

    @Test func keepsACopyOfEachBuffer() throws {
        let store = RecordingStore()
        let original = try buffer(frames: 160)

        store.add(copyOf: original)

        let kept = store.buffers()
        #expect(kept.count == 1)
        #expect(kept.first?.frameLength == 160)
        #expect(kept.first !== original)
        #expect(store.failedCopies == 0)
    }

    /// An empty buffer carries no sound, so skipping it is not a gap.
    @Test func skipsAnEmptyBufferWithoutCountingAFailure() throws {
        let store = RecordingStore()

        store.add(copyOf: try buffer(frames: 0))

        #expect(store.buffers().isEmpty)
        #expect(store.failedCopies == 0)
    }

    @Test func countsAFailedCopy() {
        let store = RecordingStore()

        store.recordFailedCopy()
        store.recordFailedCopy()

        #expect(store.failedCopies == 2)
    }

    @Test func gapsInTheRecordingAreReported() {
        #expect(AudioEngineError.recordingHasGaps(2).description.contains("2"))
    }
}
