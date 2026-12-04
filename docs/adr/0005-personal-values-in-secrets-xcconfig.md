# 0005. Read the team ID and bundle ID from Secrets.xcconfig

- Date: 2026-12-04
- Status: Accepted

## Context

Code signing needs the owner's Apple team ID and a bundle ID that is unique to the owner.
`project.yml` is in Git. Values that belong to one person should not be in it.

## Decision

We will read the team ID and the bundle ID from the variables `CMG_DEVELOPMENT_TEAM` and `CMG_BUNDLE_ID`.
`Config/Debug.xcconfig` and `Config/Release.xcconfig` set safe defaults and then include `Config/Secrets.xcconfig`,
which Git ignores. `Config/Secrets.example.xcconfig` shows the format.

## Consequences

- `project.yml` holds nothing personal, and another person can build the app with their own account.
- A new clone needs one manual step: copy the example file and fill in the two values.
- We did not choose to set the team in Xcode only, because `make generate` would overwrite that change.
