# 0009. Use the option name allowBluetoothHFP

- Date: 2026-12-04
- Status: Accepted

## Context

"Audio session" in the plan says the category option for Bluetooth HFP (Hands-Free Profile) is `.allowBluetoothHFP`
in current SDKs and `.allowBluetooth` in older ones, and asks to check Apple's documentation.

## Decision

We will use `.allowBluetoothHFP`. The iOS 27.2 SDK header `AVAudioSessionTypes.h` marks `.allowBluetooth` as deprecated,
with `.allowBluetoothHFP` as its replacement. The new name has the same value, so it also works on iOS 17.2.

## Consequences

- No deprecation warning with the current Xcode.
- The project needs an Xcode with the iOS 26 SDK or later, which the README already requires.
