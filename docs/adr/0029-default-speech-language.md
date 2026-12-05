# 0029. The default speech language is the device language with its region

- Date: 2026-12-04
- Status: Accepted

## Context

The language setting chooses the language of speech recognition and the language of the answer's voice. The app also sends it to
the gateway as `locale`. Until the user chooses a language, the app needs a default. "Speech to text" in `docs/PLAN.md` says only
that the setting chooses the language.

The first version used the identifier of the device locale in BCP 47 form (a language tag such as `en-US`). That is wrong
for a phone with a region setting that differs from its language. A phone set to English with the region Netherlands gives
`en-US-u-rg-nlzzzz`. The part `-u-rg-` is an extension: it changes formats such as dates, and it does not change the language.
The speech recogniser does not list such a tag, so the language picker in Settings had no matching entry. In a test on a Mac, the
recogniser and the voice accepted the tag and used `en-US`, so a turn would probably have worked. But the tag looks wrong, and
it goes to the gateway as it is. The review of the Settings screen found this.

## Decision

We will build the default language like this:

1. A language that the user has chosen wins. It is kept as it was saved.
2. Without a saved choice, the language is the language code of the device, then `-`, then the region of the language.
   For example `en-US` or `ar-EG`. The region is the one that belongs to the language (`Locale.Language.region`).
3. The region setting of the device (the `-u-rg-` extension) is ignored. The script is dropped: `zh-Hans-CN` gives `zh-CN`.
4. A language with no region gives the language code alone: `en` gives `en`.
5. A locale with no language gives `en-US`.

`SettingsStore` takes the device locale as a parameter, with `Locale.current` as the default. The app reads it once, at launch.
Tests pass a fixed locale.

## Consequences

- For the usual phone, the Settings picker starts on a language that speech recognition lists.
- A device language that the recogniser does not support is still the default, for example a language with a region that it
  does not list. The picker adds that language to its list, and a note under it says that speech recognition does not support it.
  We do not choose the nearest supported language for the user, because that would be a guess.
- Dropping the script means that two scripts of one language and region cannot be told apart by the default. The user can choose
  the right one in the picker.
- A change of the device language applies after the app starts again. The app does not watch the device locale.
- We did not choose these alternatives:
  - The identifier of the device locale as it is. It carries extensions that the recogniser does not list.
  - The nearest language that the recogniser supports. This needs a matching rule that nobody can check on every language.
  - Ask the user at the first start. It blocks the first use, and the rules above give a good default.
