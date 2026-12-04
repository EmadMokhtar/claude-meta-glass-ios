import CMGCore
import Testing

struct AudioRouteTests {
    private let glasses = AudioPort(id: "glasses-hfp", name: "Ray-Ban Meta", kind: .bluetoothHFP)
    private let phoneMicrophone = AudioPort(id: "built-in-mic", name: "iPhone Microphone", kind: .builtInMicrophone)
    private let receiver = AudioPort(id: "receiver", name: "Receiver", kind: .builtInReceiver)

    @Test func routeWithHFPInputUsesTheGlassesMicrophone() {
        let route = AudioRoute(inputs: [glasses], outputs: [glasses])
        #expect(route.hasBluetoothHFPInput)
    }

    @Test func routeWithOnlyThePhoneMicrophoneDoesNotUseHFP() {
        let route = AudioRoute(inputs: [phoneMicrophone], outputs: [receiver])
        #expect(!route.hasBluetoothHFPInput)
    }

    @Test func emptyRouteDoesNotUseHFP() {
        #expect(!AudioRoute.none.hasBluetoothHFPInput)
    }

    @Test func preferredInputIsTheHFPPortWhenSeveralInputsExist() {
        let preferred = AudioRoute.preferredInput(among: [phoneMicrophone, glasses])
        #expect(preferred == glasses)
    }

    @Test func noPreferredInputWithoutAnHFPPort() {
        #expect(AudioRoute.preferredInput(among: [phoneMicrophone]) == nil)
    }

    @Test(arguments: [
        (AudioPortKind.bluetoothHFP, "Bluetooth HFP"),
        (.builtInMicrophone, "iPhone microphone"),
        (.builtInReceiver, "iPhone earpiece"),
        (.builtInSpeaker, "iPhone speaker"),
        (.other("MysteryPort"), "MysteryPort"),
    ])
    func portKindLabel(kind: AudioPortKind, label: String) {
        #expect(kind.label == label)
    }

    @Test func portSummaryShowsNameAndKind() {
        #expect(glasses.summary == "Ray-Ban Meta (Bluetooth HFP)")
    }

    @Test func routeSummariesListEveryPortOrSayNone() {
        let route = AudioRoute(inputs: [glasses], outputs: [])
        #expect(route.inputSummary == "Ray-Ban Meta (Bluetooth HFP)")
        #expect(route.outputSummary == "none")
    }
}
