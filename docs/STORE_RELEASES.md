# Store releases

[Flutter checks](../.github/workflows/flutter.yml) give independent feedback on
formatting, analysis, tests and native preview builds. The
[store workflow](../.github/workflows/mobile-release.yml) verifies a published
GitHub Release, re-runs the Flutter checks, and waits for both signed builds
before either upload starts.

| GitHub Release | `pubspec.yaml` | Tag | Destinations |
| --- | --- | --- | --- |
| Prerelease | `0.2.0-beta.1+17` | `v0.2.0-beta.1` | Google Play Internal Testing and TestFlight |
| Stable release | `0.2.0+18` | `v0.2.0` | Google Play production and Apple App Review |

Both builds use the numeric store version (`0.2.0` in the examples). Always
increase the build number across beta and production uploads. Pick an unused
stable marketing version for each new App Store release.

## One-time setup

1. Choose the permanent application IDs and publisher accounts. Create the
   Play Console app, register the Apple App ID, and create the App Store
   Connect app record. Leave the sample build identifiers for local previews.
   The release jobs use the IDs below.
2. Enrol in Play App Signing, create or locate the upload key, and complete
   the first signed AAB upload in Play Console. Enable the Google Play
   Developer API and grant a service account release access to this app in
   Play Console. Set up the internal tester list, store listing and policy
   declarations, and complete any testing requirements for production access.
   [Play Developer API setup](https://developers.google.com/android-publisher/getting_started) ·
   [fastlane Play setup](https://docs.fastlane.tools/actions/upload_to_play_store/).
3. Export the Apple Distribution certificate **with its private key** as a
   password-protected `.p12`. Create an App Store Connect distribution
   provisioning profile for the app, team and certificate. Generate an App
   Store Connect team API key with the App Manager role for submissions.
   Finish the listing, privacy and compliance information for the release,
   and configure TestFlight testers in App Store Connect.
   [Apple provisioning](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/) ·
   [Apple API keys](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api).
4. In GitHub **Settings → Secrets and variables → Actions → Variables**, set
   `PLAY_PACKAGE_NAME`, `IOS_BUNDLE_ID`, and `IOS_TEAM_ID`. Use the IDs from
   the stores and the Apple Developer team. Set
   `IOS_USES_NON_EXEMPT_ENCRYPTION` to `true` or `false` after determining
   the app's export compliance. Complete any corresponding documentation in
   App Store Connect. [Apple export compliance](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/).
5. In GitHub **Settings → Environments**, create the four environments below
   and add each Actions secret to its environment. Configure deployment tag
   rules for `v*` where available. Private repositories need a GitHub plan
   that supports environment secrets. [GitHub environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

| Environment | Secret | Value |
| --- | --- | --- |
| `android-signing` | `ANDROID_UPLOAD_KEYSTORE_B64` | Base64 upload keystore |
| `android-signing` | `ANDROID_UPLOAD_STORE_PASSWORD` | Keystore password |
| `android-signing` | `ANDROID_UPLOAD_KEY_ALIAS` | Upload key alias |
| `android-signing` | `ANDROID_UPLOAD_KEY_PASSWORD` | Upload key password |
| `ios-signing` | `IOS_DISTRIBUTION_P12_B64` | Base64 certificate and private key export |
| `ios-signing` | `IOS_DISTRIBUTION_P12_PASSWORD` | Certificate export password |
| `ios-signing` | `IOS_APP_STORE_PROFILE_B64` | Base64 App Store `.mobileprovision` |
| `google-play` | `PLAY_SERVICE_ACCOUNT_JSON` | Service account JSON text |
| `app-store` | `ASC_KEY_ID` | App Store Connect API key ID |
| `app-store` | `ASC_ISSUER_ID` | App Store Connect API issuer ID |
| `app-store` | `ASC_KEY_P8_B64` | Base64 App Store Connect `.p8` private key |

Encode each binary on a trusted machine with
`base64 < "/path/outside/repository/file" | tr -d '\n'` and save the result
directly in GitHub Secrets. Keep original credentials outside the checkout.
Rotate repository secrets when credentials expire or are replaced.

For local Android release builds, set `KP_ANDROID_APPLICATION_ID` and put a
local `android/key.properties` in the ignored path with `storeFile`,
`storePassword`, `keyAlias` and `keyPassword`. Use an absolute keystore
path outside the checkout. Debug builds continue using the standard debug key.

## Run a release

1. Update the `version:` field in `pubspec.yaml` on a PR and merge it to
   `main`. Confirm the checks and native preview builds are green.
2. Have the store listing, release notes and review information ready for a
   stable release. In GitHub **Releases**, create a release with the matching
   tag at that commit. Tick **Set as a pre-release** for a beta tag. Publish
   the release when ready to send the builds. For a beta, configure internal
   testers in both stores and install the builds on test devices before
   publishing a stable release.
3. Check the **Mobile store release** Actions run and verify the result in
   each store. For stable releases, Apple publishes after approval. Google
   follows Play review and the account's publishing settings.

## Recover a failed release

A signing failure stops both uploads. After the uploads start, the stores
process them independently. Check both consoles before retrying. For a
transient failure before a store accepts its build, fix the cause and rerun
the failed job while the signed artifact is available. If the store already
accepted the binary, select it and complete submission in that console.
Use a new build number and release for a binary fix. Keep uploads sequential
across versions so store processing and review remain easy to track.
