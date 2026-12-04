import AVFAudio
import CMGCore

/// The microphone permission of iOS. The question text is `NSMicrophoneUsageDescription` in Info.plist.
public struct SystemMicrophonePermission: MicrophonePermission {
    public init() {}

    public func request() async -> Bool {
        // iOS asks the user only the first time. Later calls return the stored answer at once.
        await AVAudioApplication.requestRecordPermission()
    }
}
