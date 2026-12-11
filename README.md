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

Install [Flutter stable](https://docs.flutter.dev/install) and use
`flutter doctor` to check your Android SDK or Xcode setup. To update an existing
installation, run `flutter channel stable` and then `flutter upgrade`. Run these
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
flutter build web --dart-define=KP_WEB_LIVE=true
python tool/kp_web_dev.py
```

Open [the local browser preview](http://127.0.0.1:8080/). This local helper keeps
programme and sign-in on the same origin. Plain `flutter run -d chrome` does
not connect to Django.

### Try the offline Book reader

The app does not bundle a book. Without a configured manifest, **Book**
shows the unpublished state in debug and release builds.

To try an on-demand download locally, run **python tool/kp_book_preview.py**
and rebuild with:

    --dart-define=KP_BOOK_MANIFEST_URL=http://127.0.0.1:8081/manifest.json

Open **Book → Check for updates → Download**. The first action fetches only
the metadata; the second saves the synthetic EPUB for offline reading.
See [Book download configuration](lib/features/book/README.md) for the
manifest format and release setup.

## Checks

```sh
flutter gen-l10n
dart format --output=none --set-exit-if-changed .
flutter analyze --no-pub --fatal-warnings --fatal-infos
flutter test --no-pub --coverage
```

The **Flutter checks** workflow runs on pull requests and pushes to `main`.
It runs Dart checks and the web preview. The separate **Mobile previews**
workflow automatically builds Android and iOS artifacts on app-related changes.
The macOS runner queue does not affect the Flutter checks workflow.

Run these commands locally after restoring dependencies to reproduce the builds.

```sh
flutter build apk --debug --no-pub
flutter build ios --simulator --debug --no-codesign --no-pub
```

Android CI uses JDK 17, Android SDK platforms 35 and 36, build tools 36.0.0,
NDK 28.2.13676358, and CMake 3.22.1. iOS CI uses the macOS runner's default
Xcode and checks the iOS SDK before building. CI resolves the current Flutter
stable revision on each job, caches that exact revision, and logs the version.
Keep `pubspec.lock` with dependency changes. When updating Gradle, update the
wrapper and both checksums together.

## Store releases

After the one-time store and signing setup, merge the version bump to `main`
and publish a regular GitHub Release (for example `v1.0.0`). Store releases
target production only. Android goes to Play production review by default;
when enabled, iOS stages the build in App Store Connect for manual review.
The manual **Mobile store release** run builds a signed Android bundle without
uploading it to a store.
See the [store release runbook](docs/STORE_RELEASES.md) for setup and recovery.

## App translations

English is the default; visitors can choose Danish, Norwegian Bokmål,
Norwegian Nynorsk, Swedish or Finnish in Settings. The choice is stored on the
device and works offline. The six ARB files are in `lib/l10n/`; review the
draft translations with native speakers before shipping to the stores.

Use the English ARB as the template. Preserve ICU arguments such as `{title}`
and `{rating}`. Run `flutter gen-l10n` after edits; don't edit generated files.
Missing messages are reported in `.dart_tool/untranslated_messages.json`.

Nynorsk uses a dedicated app catalogue and local weekday names. Stock Flutter
controls with no Nynorsk locale (for example text editing actions) use Bokmål.
Programme descriptions and EPUB content are not automatically translated.

See the [plan for editable online texts](docs/LOCALIZED_CONTENT.md).
