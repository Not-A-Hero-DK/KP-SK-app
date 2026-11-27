# KP / SK app

The Flutter app ships a bundled preview programme so development works without
organiser accounts, private credentials, or a running backend. The programme
marks the bundled activities as examples. Favourites are stored on the device.

Developed by **Mads Heimdal Thy** and **Not A Hero**. See the
[project plan](docs/PROJECT_PLAN.md), [design direction](docs/DESIGN_DIRECTION.md),
[technical design](docs/TECHNICAL_DESIGN.md), and [delivery plan](docs/DELIVERY_PLAN.md).

## Run locally

Install [Flutter 3.50.1](https://github.com/flutter/flutter/releases/tag/3.50.1)
and use `flutter doctor` to check your Android SDK or Xcode setup. Run these
commands from this directory.

```sh
flutter pub get --enforce-lockfile
flutter run
```

Select an Android emulator/device or an iOS simulator/device when prompted.
Use `flutter devices` to list targets. Opening the app and selecting **Browse
programme** lets you filter either event and save overlapping activities to
exercise **My schedule**.

Run `flutter run -d chrome` for the browser preview. It stores favourites in
the current browser profile. The preview is also built and tested in CI.

## Checks

```sh
flutter gen-l10n
dart format --output=none --set-exit-if-changed .
flutter analyze --no-pub --fatal-warnings --fatal-infos
flutter test --no-pub --coverage
```

The **Flutter checks** workflow runs on pull requests, pushes to `main`, and
manual runs. The checks, Android build, and iOS build report independently.
Successful runs provide an Android debug APK, an iOS simulator app, test
coverage, and the untranslated-message report in the Actions run's artifacts.

Run these commands locally after restoring dependencies to reproduce the builds.

```sh
flutter build apk --debug --no-pub
flutter build ios --simulator --debug --no-codesign --no-pub
```

Android CI uses JDK 17, Android SDK platforms 35 and 36, build tools 36.0.0,
NDK 28.2.13676358, and CMake 3.22.1. iOS CI uses Xcode 26.6 on macOS.
Keep `pubspec.lock` with dependency changes. When updating Gradle, update the
wrapper and both checksums together.

## Store releases

After the one-time store and signing setup, merge the version bump to `main`
and publish a GitHub Release. Prereleases go to Play Internal Testing and to
the configured TestFlight groups when iOS distribution is enabled. Stable
releases stage builds in the enabled stores for you to submit for review.
The manual **Mobile store release** run builds the first signed Android
bundle for manual upload to Play Console.
See the [store release runbook](docs/STORE_RELEASES.md) for setup and recovery.

## App translations

| Language | Catalogue | Availability |
| --- | --- | --- |
| English | `lib/l10n/app_en.arb` | Active and the default |
| Danish | `lib/l10n/app_da.arb` | Draft catalogue |
| Norwegian Bokmål | `lib/l10n/app_nb.arb` | Draft catalogue |
| Swedish | `lib/l10n/app_sv.arb` | Draft catalogue |
| Finnish | `lib/l10n/app_fi.arb` | Draft catalogue |

Put UI labels, actions, accessibility text, and error messages in the English
ARB, then translate the same keys in the relevant draft catalogues. Preserve
named placeholders such as `{title}` and `{rating}`. Leave missing keys out of
the draft so Flutter uses the English text and reports the missing key in
`.dart_tool/untranslated_messages.json`. Run `flutter gen-l10n` after edits.
Edit the ARBs directly. Flutter recreates the generated Dart files.

Draft languages stay off in the UI until their translations are reviewed. To
release one, include it in `_releasedLocales` in `lib/app/conference_app.dart`,
add a saved language selection with English as its default, and declare the
released language in the iOS bundle. Adjust fallback tests to use keys that
are deliberately missing from the tested draft.

Programme titles and descriptions are content fields. The current preview
reads them from `assets/programme_preview.json`. Translations for live
programme and other organiser content will come through the content feed.
