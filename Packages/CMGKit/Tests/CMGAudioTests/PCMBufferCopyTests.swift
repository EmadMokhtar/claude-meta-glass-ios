import AVFAudio
@testable import CMGAudio
import Testing

struct PCMBufferCopyTests {
    /// The input node's format on an HFP route is 16 kHz (or 8 kHz) mono float, not interleaved.
    @Test func copyHasTheSameFormatAndSamples() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let original = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 160))
        original.frameLength = 100
        let source = try #require(original.floatChannelData?[0])
        for index in 0..<100 {
            source[index] = Float(index) / 100
        }

        let copy = try #require(original.deepCopy())

        #expect(copy.format == original.format)
        #expect(copy.frameLength == 100)
        let copied = try #require(copy.floatChannelData?[0])
        #expect(Array(UnsafeBufferPointer(start: copied, count: 100)) == Array(UnsafeBufferPointer(start: source, count: 100)))
    }

    /// The tap may reuse its buffer after the block returns, so the copy must not share memory.
    @Test func copyDoesNotShareMemoryWithTheOriginal() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 2))
        let original = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 10))
        original.frameLength = 10
        let channels = try #require(original.floatChannelData)
        for channel in 0..<2 {
            for frame in 0..<10 {
                channels[channel][frame] = 0.25
            }
        }

        let copy = try #require(original.deepCopy())
        channels[1][3] = 0.5

        #expect(copy.floatChannelData?[1][3] == 0.25)
        #expect(copy.floatChannelData?[0] != original.floatChannelData?[0])
    }
}
