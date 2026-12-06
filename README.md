# KP / SK app

The Flutter app loads the Knudepunkt programme and connects to My KP.
Favourites are stored on the device. No sample programme is bundled.

Developed by **Mads Heimdal Thy** and **Not A Hero**. See the
[project plan](docs/PROJECT_PLAN.md), [design direction](docs/DESIGN_DIRECTION.md),
[technical design](docs/TECHNICAL_DESIGN.md), and [delivery plan](docs/DELIVERY_PLAN.md).

## Develop in a container

For Flutter, Android builds and browser development without host SDK setup, use
[the VS Code Dev Container](.devcontainer/README.md).

## Run locally

Install [Flutter 3.50.1](https://github.com/flutter/flutter/releases/tag/3.50.1)
and use `flutter doctor` to check your Android SDK or Xcode setup. Run these
commands from this directory.

```sh
flutter pub get --enforce-lockfile
flutter run
```

Select an Android emulator/device or an iOS simulator/device when prompted.
Use `flutter devices` to list targets. A build without a backend can open
the guide and settings, but cannot load programme items or sign in.

### Connect to the local backend

Start Django. On the standard Android emulator, debug builds default to
`http://127.0.0.1:8000`, which reaches Django via `adb reverse`. Run
`adb reverse tcp:8000 tcp:8000` once per emulator session, then use
`flutter run` with that emulator selected. No local default is used on physical
phones or in profile/release builds. Android store builds use the official
HTTPS My KP host; sign-in needs the companion API to be deployed.

To override the origin, pass `KP_API_URL`. On an
Android emulator, use the development machine's alias and add `10.0.2.2`
to Django's local `ALLOWED_HOSTS`.

```sh
flutter run --dart-define=KP_API_URL=http://10.0.2.2:8000
```

If Django already accepts `127.0.0.1`, Android Debug Bridge can forward the
emulator's loopback port to the development machine without changing Django.

```sh
adb reverse tcp:8000 tcp:8000
flutter run --dart-define=KP_API_URL=http://127.0.0.1:8000
```

For an iOS simulator on the same machine as Django, use
`--dart-define=KP_API_URL=http://localhost:8000`. For a physical device, use
the development machine's LAN address, allow that host in Django, and bind
the server to an interface the device can reach. Use the same origin for
programme and account requests. Builds outside debug mode require HTTPS
when `KP_API_URL` is set.

`KP_API_URL` is a build-time setting. Stop and rerun the app with the flag;
hot reload cannot change it.

In the connected app, open **My KP** in the bottom bar and sign in with
your My KP email and password. **My schedule** separates registered sessions
from the favourites you star in **Programme**. Favourites stay on the device
across sign-out. The local backend's `seed_local_mobile_programme` command
adds the four optional development examples without bundling them in the app.

### Connect in a local browser

With Django running at `http://localhost:8000`, build and serve the app from
this repo:

```sh
flutter build web --dart-define=KP_WEB_LIVE=true --dart-define=KP_BOOK_PREVIEW=true
python tool/kp_web_dev.py
```

Open [the local browser preview](http://127.0.0.1:8080/). This local helper keeps
programme and sign-in on the same origin. Plain `flutter run -d chrome` does
not connect to Django.


### Try the offline Book reader

Native debug builds show a clearly marked **Pride and Prejudice** placeholder
in **Book**. The official book still shows as unpublished in ordinary release
builds. To enable the preview in a release-mode browser build, pass
`--dart-define=KP_BOOK_PREVIEW=true` as shown above. The placeholder is an
unmodified, credited Standard Ebooks EPUB and needs no sign-in or download

after the app itself is loaded.

To test a newer edition in the browser, run `python tool/kp_book_preview.py`
in another terminal, and add this flag to the web build above:

```sh
--dart-define=KP_BOOK_MANIFEST_URL=http://127.0.0.1:8081/manifest.json
```

Open **Book → Check for updates → Update**. The test server generates a
distinct second revision with a marker at the end of Chapter I. On an Android
emulator, forward port 8081 with `adb reverse tcp:8081 tcp:8081` to use the
same manifest URL. For a deployed test, use a trusted HTTPS manifest with
`schema`, monotonic `revision`, same-origin `url`, `bytes` and `sha256`.
Updates are manual; no background publishing service is configured.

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

Programme titles and descriptions come from the backend API. Translations
for the programme and other organiser content will come through the feed.
