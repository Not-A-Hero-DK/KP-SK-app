# Develop KP/SK in a container

Use VS Code with the [Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) and a running Linux-container Docker engine. On Windows, use Docker Desktop with the WSL 2 backend. The image is Linux/amd64, the same architecture as the Android CI job; ARM hosts need amd64 emulation, and are not a validated target.

1. Open the KP/SK app folder in VS Code. In the Command Palette, run **Dev Containers: Reopen in Container**.
2. On the first open, Docker downloads the Flutter and Android SDKs, and VS Code installs the Flutter/Dart extensions in the container. The Android SDK is installed using its command-line tools and licenses. No separate Flutter, Dart, Java or Android Studio install is required on the host for building or testing in the container.
3. In the container terminal, try `flutter test --no-pub`, `flutter analyze --no-pub`, and `flutter build apk --debug --no-pub`. The APK lands at `build/app/outputs/flutter-apk/app-debug.apk`.

The first build is larger and slower than subsequent opens: it includes the Android NDK and Flutter artifacts, not an emulator image. The container uses the same pinned Flutter version and Android package versions as CI. If moving an existing checkout between Windows Flutter and Linux Flutter, avoid running both against the same checkout simultaneously. If generated native/build paths go stale after switching, run `flutter clean` and then `flutter pub get --enforce-lockfile` on the side you are switching to. For a separate, clean Linux checkout, VS Code also supports **Dev Containers: Clone Repository in Container Volume**.

## Browser preview

The fastest edit-and-preview loop is:

```sh
flutter run -d web-server --web-port 8080
```

Open [the forwarded preview](http://127.0.0.1:8080/). This mode does not connect to My KP.

For a real programme and login, leave the existing Windows My KP dev server running on its normal loopback port 8000, then run these in the container on Docker Desktop:

```sh
flutter build web --no-pub --dart-define=KP_WEB_LIVE=true --dart-define=KP_BOOK_PREVIEW=true
python3 tool/kp_web_dev.py --docker-host
```

Open [the same forwarded address](http://127.0.0.1:8080/) and use **My KP → Sign in to My KP**. The proxy uses Docker Desktop's `host.docker.internal` only for this opt-in mode; it is not a deployed My KP instance. Stop any previous host-side browser preview using 8080 before opening the forwarded port. A plain Docker Engine on Linux may not provide that hostname automatically, so this host-backend route is documented for Docker Desktop. The APK, unit tests and unconnected web preview do not need Django running.

## Android and iOS

The container builds APKs but does not run an Android emulator or expose an ADB server on the network. On your Windows host, use your existing emulator or a phone with Platform-Tools. In a **host** PowerShell terminal with the emulator running, from the project root:

```powershell
$adb = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
& $adb -s emulator-5554 reverse tcp:8000 tcp:8000
& $adb -s emulator-5554 install -r build/app/outputs/flutter-apk/app-debug.apk
```

Use your emulator ID and actual `adb.exe` path if they differ. If Android reports `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, the prior app and container APK have different debug signing keys. Use a fresh emulator to keep your existing app data intact. Start the installed app on the emulator. Debug builds on the standard emulator use My KP on the forwarded port. A physical phone can install the APK too, but needs an explicit reachable backend URL at build time for My KP; the emulator-only default does not apply. If you need native hot reload through the Windows emulator today, use the existing host-side Flutter workflow instead of this build-and-install path.

Building or running the iOS app/simulator needs macOS and Xcode; it cannot run in this Linux container.
