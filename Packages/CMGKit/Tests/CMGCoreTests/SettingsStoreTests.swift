import CMGCore
import Foundation
import Testing

struct SettingsStoreTests {
    /// Makes a `UserDefaults` that is private to one test, and removes it when the test ends.
    private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let suiteName = "cmg.tests.settings.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Could not create the UserDefaults suite \(suiteName)")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }
        try body(defaults)
    }

    @Test func gatewayAddressIsEmptyByDefault() {
        withDefaults { defaults in
            #expect(SettingsStore(defaults: defaults).gatewayAddress == "")
        }
    }

    @Test func localeIdentifierDefaultsToTheDeviceLocaleInBCP47Form() {
        withDefaults { defaults in
            #expect(SettingsStore(defaults: defaults).localeIdentifier == Locale.current.identifier(.bcp47))
        }
    }

    @Test func gatewayAddressRoundTrips() {
        withDefaults { defaults in
            let settings = SettingsStore(defaults: defaults)
            settings.gatewayAddress = "mac.local:8080"
            #expect(settings.gatewayAddress == "mac.local:8080")
        }
    }

    @Test func localeIdentifierRoundTrips() {
        withDefaults { defaults in
            let settings = SettingsStore(defaults: defaults)
            settings.localeIdentifier = "ar-EG"
            #expect(settings.localeIdentifier == "ar-EG")
        }
    }

    @Test func aNewStoreOnTheSameDefaultsSeesTheSavedValues() {
        withDefaults { defaults in
            let first = SettingsStore(defaults: defaults)
            first.gatewayAddress = "192.168.1.5:8080"
            first.localeIdentifier = "de-DE"

            let second = SettingsStore(defaults: defaults)
            #expect(second.gatewayAddress == "192.168.1.5:8080")
            #expect(second.localeIdentifier == "de-DE")
        }
    }

    // MARK: gatewayConfiguration(settings:tokens:)

    @Test func noTokenGivesNoConfiguration() {
        withDefaults { defaults in
            let settings = SettingsStore(defaults: defaults)
            settings.gatewayAddress = "mac.local:8080"
            #expect(gatewayConfiguration(settings: settings, tokens: InMemoryTokenStore()) == nil)
        }
    }

    @Test func noAddressGivesNoConfiguration() {
        withDefaults { defaults in
            let settings = SettingsStore(defaults: defaults)
            #expect(gatewayConfiguration(settings: settings, tokens: InMemoryTokenStore(token: "secret")) == nil)
        }
    }

    @Test func addressAndTokenGiveAConfigurationWithTheNormalisedURL() throws {
        try withDefaults { defaults in
            let settings = SettingsStore(defaults: defaults)
            settings.gatewayAddress = " mac.local:8080/ "
            let configuration = try #require(
                gatewayConfiguration(settings: settings, tokens: InMemoryTokenStore(token: "secret"))
            )
            #expect(configuration.baseURL.absoluteString == "http://mac.local:8080")
            #expect(configuration.token == "secret")
        }
    }

    @Test func theConfigurationFollowsLaterChanges() throws {
        try withDefaults { defaults in
            let settings = SettingsStore(defaults: defaults)
            let tokens = InMemoryTokenStore()
            settings.gatewayAddress = "mac.local:8080"
            #expect(gatewayConfiguration(settings: settings, tokens: tokens) == nil)

            try tokens.save("first")
            #expect(gatewayConfiguration(settings: settings, tokens: tokens)?.token == "first")

            try tokens.delete()
            #expect(gatewayConfiguration(settings: settings, tokens: tokens) == nil)
        }
    }
}
