import Foundation
import Speech

/// The languages that speech recognition supports, for the language setting.
public enum SpeechLanguages {
    /// The BCP-47 identifiers of the languages that the speech recogniser supports, for example `en-US`, sorted.
    public static func supported() -> [String] {
        Set(SFSpeechRecognizer.supportedLocales().map { $0.identifier(.bcp47) }).sorted()
    }
}
