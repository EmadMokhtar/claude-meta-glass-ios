import AVFAudio
@testable import CMGAudio
import Testing

/// The check of the input format before a tap on input bus 0. While the route changes, the input can report
/// no sample rate or no channels for a moment. A tap with that format raises an Objective-C exception, which
/// Swift cannot catch, so the app would crash. The check refuses such a format with an error instead.
///
/// These tests build the formats by hand, so they need no audio hardware. That `startInputTap(_:)` and
/// `record(for:)` run the check on the input of a running engine needs a route change on the phone.
struct InputFormatTests {
    @Test func acceptsTheFormatOfABluetoothMicrophone() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))

        try AudioEngineController.checkInputFormat(format)
    }

    @Test func refusesAnInputWithNoSampleRate() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 0, channels: 1))

        #expect(throws: AudioEngineError.noInput) {
            try AudioEngineController.checkInputFormat(format)
        }
    }

    @Test func refusesAnInputWithNoChannels() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 0))

        #expect(throws: AudioEngineError.noInput) {
            try AudioEngineController.checkInputFormat(format)
        }
    }

    @Test func refusesTheEmptyFormatOfAMissingInput() throws {
        // An input node with no input reports this: 0 channels and 0 Hz.
        var description = AudioStreamBasicDescription()
        let format = try #require(AVAudioFormat(streamDescription: &description))

        #expect(throws: AudioEngineError.noInput) {
            try AudioEngineController.checkInputFormat(format)
        }
    }
}
