# 0015. Prefer the first Bluetooth HFP input

- Date: 2026-12-04
- Status: Accepted

## Context

"Audio session" in the plan says to use `setPreferredInput` when several inputs exist, but names no rule for
choosing one. Two HFP devices at once (for example the glasses and AirPods) are possible.

## Decision

We will prefer the first Bluetooth HFP input in iOS's list of available inputs, and only when the current input is
not HFP already. If the call fails, the app logs it and goes on with iOS's choice.

## Consequences

- The glasses become the microphone in the common case of one HFP device.
- With two HFP devices, the choice may be wrong. We did not match on device names, because the glasses' Bluetooth
  name is not documented. The Home screen shows which device is in use.
