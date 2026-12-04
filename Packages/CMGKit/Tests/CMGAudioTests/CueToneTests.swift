import AVFAudio
@testable import CMGAudio
import CMGCore
import Testing

struct CueToneTests {
    private static let sampleRate = 44_100.0

    @Test(arguments: Cue.allCases)
    func lengthMatchesTheSegments(cue: Cue) {
        let tone = CueTone.tone(for: cue)
        let expected = tone.segments.reduce(0) { $0 + Int(($1.duration * Self.sampleRate).rounded()) }

        #expect(tone.samples(sampleRate: Self.sampleRate).count == expected)
    }

    @Test(arguments: Cue.allCases)
    func isShort(cue: Cue) {
        let duration = CueTone.tone(for: cue).segments.reduce(0) { $0 + $1.duration }
        #expect(duration > 0)
        #expect(duration <= 0.25)
    }

    @Test(arguments: Cue.allCases)
    func neverLouderThanItsAmplitude(cue: Cue) {
        let tone = CueTone.tone(for: cue)
        let peak = tone.samples(sampleRate: Self.sampleRate).map(abs).max() ?? 0

        #expect(peak > 0)
        #expect(peak <= tone.amplitude)
    }

    /// A tone that starts or stops at full volume makes an audible click.
    @Test(arguments: Cue.allCases)
    func startsAndEndsInSilence(cue: Cue) {
        let samples = CueTone.tone(for: cue).samples(sampleRate: Self.sampleRate)

        #expect(abs(samples.first ?? 1) < 0.001)
        #expect(abs(samples.last ?? 1) < 0.001)
    }

    @Test func everyCueSoundsDifferent() {
        let tones = Cue.allCases.map { CueTone.tone(for: $0).segments }
        #expect(Set(tones.map { $0.map(\.frequency) }).count == Cue.allCases.count)
    }

    @Test func bufferHoldsTheSamplesAsMonoFloat() throws {
        let tone = CueTone.tone(for: .confirm)
        let samples = tone.samples(sampleRate: Self.sampleRate)

        let buffer = try #require(tone.makeBuffer(sampleRate: Self.sampleRate))

        #expect(buffer.format.channelCount == 1)
        #expect(buffer.format.commonFormat == .pcmFormatFloat32)
        #expect(buffer.format.sampleRate == Self.sampleRate)
        #expect(Int(buffer.frameLength) == samples.count)
        let channel = try #require(buffer.floatChannelData?[0])
        #expect(Array(UnsafeBufferPointer(start: channel, count: samples.count)) == samples)
    }
}
