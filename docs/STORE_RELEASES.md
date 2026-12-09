# Store releases

The [Mobile store release workflow](../.github/workflows/mobile-release.yml)
checks the Flutter source from `main` or the released tag and signs the
required builds. Each store upload waits for its own signed build. To set up
Play Internal Testing first, configure only the Android variables and secrets
below. Enable iOS distribution once App Store Connect and iOS signing are ready.

| GitHub action | `pubspec.yaml` | Tag | Result |
| --- | --- | --- | --- |
| Run workflow from `main` | `0.1.0+1` or `0.1.0-beta.1+2` | | Signed Android App Bundle with build number 1 for the first Play Console upload |
| Publish a prerelease | `0.1.0-beta.1+2` | `v0.1.0-beta.1` | Google Play Open Testing and the configured TestFlight groups if iOS distribution is enabled |
| Publish a stable release | `0.1.0+3` | `v0.1.0` | Google Play production draft and, if enabled, an Apple App Store version with the build selected |

The stores get the numeric marketing version and build number, for example
`0.1.0 (2)`. Increase the build number across every store upload, including
the first manual upload. Use a new stable marketing version for each App
Store release. A GitHub draft is inert until it is published.

For Play release notes, include one UTF-8 file per store locale at
`fastlane/metadata/android/<locale>/changelogs/<build>.txt` in the release commit.
Use en-GB, da-DK, fi-FI, no-NO and sv-SE. CI uploads these with the bundle
without changing the listing or screenshots. It rejects a partial set and
skips notes when no files are supplied. App Store Connect and Google Play still
apply their own review and account requirements.

The optional `rebuild-beta-tag` workflow input is an artifact-only recovery
build. It does not publish to any store. For future releases, use a published
GitHub prerelease to trigger automatic Open Testing distribution.

## Publisher and app identity

Decide which organisation should own the listing, publisher identity and
signing keys before creating either store record. Use organisation accounts
if the organisation should appear as the publisher. Choose permanent
reverse-domain application IDs under its control. You can use the same
identifier on both platforms. [Apple Developer enrollment](https://developer.apple.com/programs/enroll/) ·
[Choose a Google Play account type](https://support.google.com/googleplay/android-developer/answer/13634885).

## GitHub configuration

In [Actions variables](https://github.com/Not-A-Hero-DK/KP-SK-app/settings/variables/actions),
add these repository variables.

| Variable | Value |
| --- | --- |
| `PLAY_PACKAGE_NAME` | Permanent Android application ID. The first AAB establishes it in Play Console. |
| `IOS_STORE_RELEASES_ENABLED` | Set to `true` when Apple signing and App Store Connect are configured. If unset or false, both the simulator preview and signed iOS builds are skipped before requesting a macOS runner. |
| `IOS_BUNDLE_ID` | Explicit Bundle ID registered with Apple and selected on the app record. |
| `IOS_TEAM_ID` | Apple Developer Team ID. |
| `IOS_TESTFLIGHT_GROUPS` | Exact TestFlight internal group names, comma-separated if there is more than one. |
| `IOS_USES_NON_EXEMPT_ENCRYPTION` | `true` or `false` for the shipping build, based on its export compliance. Complete any related documentation in App Store Connect. |

In [GitHub environments](https://github.com/Not-A-Hero-DK/KP-SK-app/settings/environments),
start with `android-signing` and `google-play`. Add `ios-signing` and
`app-store` for iOS distribution. Put the secrets in the matching
environments. Set a `v*` tag deployment rule for each environment. Add a
`main` branch rule to `android-signing` for the first-build run. Environment
secrets for this private organisation repository require GitHub Team or Enterprise.
[GitHub environment availability](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) ·
[Apple export compliance](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/).

| Environment | Secret | Value |
| --- | --- | --- |
| `android-signing` | `ANDROID_UPLOAD_KEYSTORE_B64` | Base64 upload keystore |
| `android-signing` | `ANDROID_UPLOAD_STORE_PASSWORD` | Keystore password |
| `android-signing` | `ANDROID_UPLOAD_KEY_ALIAS` | Upload key alias |
| `android-signing` | `ANDROID_UPLOAD_KEY_PASSWORD` | Upload key password |
| `ios-signing` | `IOS_DISTRIBUTION_P12_B64` | Base64 Apple Distribution certificate and private key export |
| `ios-signing` | `IOS_DISTRIBUTION_P12_PASSWORD` | Certificate export password |
| `ios-signing` | `IOS_APP_STORE_PROFILE_B64` | Base64 App Store Connect `.mobileprovision` |
| `google-play` | `PLAY_SERVICE_ACCOUNT_JSON` | Service account JSON text |
| `app-store` | `ASC_KEY_ID` | App Store Connect API key ID |
| `app-store` | `ASC_ISSUER_ID` | App Store Connect API issuer ID |
| `app-store` | `ASC_KEY_P8_B64` | Base64 App Store Connect `.p8` private key |

On macOS, copy each Base64 value directly to the clipboard with
`base64 < "/path/outside/repository/file" | tr -d '\n' | pbcopy`. Paste it into
the corresponding GitHub secret. Save the original files in your team's
credential storage outside the checkout. Update the secrets when credentials
expire or are replaced.

## Apple Developer and App Store Connect

1. In the [Apple Developer account](https://developer.apple.com/account/),
   open **Certificates, Identifiers & Profiles → Identifiers** and register
   an explicit App ID matching `IOS_BUNDLE_ID`. In
   [App Store Connect](https://appstoreconnect.apple.com/), open **Apps → + →
   New App**, choose iOS and the Bundle ID, and fill in the store name,
   primary language and SKU. Confirm any account agreements.
   [Create an app record](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/).
2. In **Certificates, Identifiers & Profiles**, create or reuse an **Apple
   Distribution** certificate. Export the certificate with its private key
   from Keychain Access as a password-protected `.p12`. Create an **App Store
   Connect** distribution provisioning profile for the same App ID and
   certificate. Add the corresponding `ios-signing` secrets.
   [Create the provisioning profile](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/).
3. In App Store Connect, go to **Users and Access → Integrations →
   App Store Connect API → Team Keys**. The Account Holder requests API
   access if needed. Create a key with the **App Manager** role. Download the
   `.p8` and record its Key ID and the team's Issuer ID for the `app-store`
   secrets. The workflow uses the key to upload builds, assign TestFlight
   groups and attach builds to App Store draft versions.
   [App Store Connect API keys](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api).
4. In your app, open **TestFlight → Internal Testing → +** and create the
   intended groups. Leave **Enable automatic distribution** off and set
   `IOS_TESTFLIGHT_GROUPS` to their exact names. Invite eligible App Store
   Connect users to each group. These groups receive the prerelease builds
   selected by CI. Use the same setting for other groups that should only
   receive selected builds. Attendees without App Store Connect access need
   an external TestFlight group and Apple's beta review process.
   [Add internal testers](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/) ·
   [Invite external testers](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/).
5. For App Review, complete **App Information**, **App Privacy**, pricing and
   availability, and the app version's description, screenshots, support URL,
   privacy policy URL and App Review contact details. Complete the age rating
   and any export compliance questions. If distributing in the EU, declare
   trader status and provide any required verification.
   [App privacy](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/) ·
   [EU trader status](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/).
6. Set `IOS_STORE_RELEASES_ENABLED` to `true` to include iOS in GitHub Releases.

## Google Play Console and Google Cloud

1. In [Play Console](https://play.google.com/console/), complete developer
   account verification and create the app with its store name, language,
   app type and pricing choice. Under **Test and release → Testing →
   Internal testing → Testers**, add the testers' Google accounts to an email
   list and save. Share the opt-in link once the first internal release is
   available. [Configure Play testing](https://support.google.com/googleplay/android-developer/answer/9845334).
2. Generate and back up an upload keystore. Add the four `android-signing`
   secrets and set `PLAY_PACKAGE_NAME` before the first build. This command
   creates an upload keystore with the alias `kp-sk-upload`.

   ```sh
   keytool -genkeypair -v -keystore "/path/outside/repository/kp-sk-upload.jks" \
     -storetype JKS -alias kp-sk-upload -keyalg RSA -keysize 2048 -validity 10000
   ```

   If the Play app already has an upload certificate, use its matching
   keystore. Play App Signing uses the app signing key for devices and
   verifies uploads using the upload key.
   [Play App Signing](https://support.google.com/googleplay/android-developer/answer/9842756).
3. If Play Console has yet to accept a bundle for this app, use [Actions → Mobile store release](https://github.com/Not-A-Hero-DK/KP-SK-app/actions/workflows/mobile-release.yml)
   and choose **Run workflow → main**. Download `android-store-bundle` from
   the run and extract `app-release.aab`. This manual workflow reserves build
   number 1 for the first upload, including after the beta version bump. In **Internal testing → Create new
   release**, set up Play App Signing and upload the AAB. Finish the first
   internal release from Play Console. Google reviews an app's first internal
   rollout. To defer that review, save the release as a draft and wait to
   publish your first GitHub prerelease until the manual internal release is
   available. Use a higher build number for the GitHub prerelease. This manual
   upload establishes the package before fastlane uses the Publishing API.
   [Prepare a Play release](https://support.google.com/googleplay/android-developer/answer/9859348) ·
   [Review and publishing for internal tests](https://support.google.com/googleplay/android-developer/answer/9859654) ·
   [fastlane's first upload requirement](https://docs.fastlane.tools/actions/upload_to_play_store/#quick-start).
4. In Google Cloud, enable **Google Play Android Developer API** for a project.
   Create a service account and download its JSON key for
   `PLAY_SERVICE_ACCOUNT_JSON`. In **Play Console → Users and permissions →
   Invite new users**, enter the service account email and grant app-specific
   access to **View app information (read only)** and **Release apps to testing
   tracks**. For stable release automation later, also grant **Release to
   production, exclude devices, and use Play App Signing**. A human can manage
   tester lists and submit production drafts.
   [Publishing API setup](https://developers.google.com/android-publisher/getting_started) ·
   [Play Console permissions](https://support.google.com/googleplay/android-developer/answer/9844686).
5. For production, finish the store listing, screenshots, app icon and
   feature graphic. Complete **App content** declarations, including app
   access, ads, data safety, privacy policy, content rating and target
   audience, plus the production countries and pricing. For personal accounts
   created after November 13, 2023, run a closed test with at least 12 opted-in
   testers for 14 continuous days and apply for production access.
   [Personal account testing requirements](https://support.google.com/googleplay/android-developer/answer/14151465) ·
   [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469).

## Publish a GitHub Release

1. Merge the `pubspec.yaml` version bump into `main`. Confirm Flutter checks
   and native previews are green. Create a GitHub Release using the matching
   tag at that commit. For a beta tag, tick **Set as a pre-release**. Publish
   the GitHub Release to trigger the workflow.
2. For a prerelease, verify the build number in **Play Console → Internal
   testing** and install it with a tester account using the opt-in link. If
   iOS distribution is enabled, also verify the build in each configured
   **TestFlight → Internal Testing** group. Complete any first-build review
   or export compliance prompts in the stores.
3. For a stable release, verify both staged build numbers. The workflow waits
   for iOS processing, attaches the build to the editable App Store version,
   and selects manual publication after approval. In **App Store Connect →
   Apps → KP / SK → iOS version**, verify the build, fill in the final review
   details, then click **Add for Review → Submit for Review**.
   [Submit to Apple App Review](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app) ·
   [Apple release options](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/select-an-app-store-version-release-option).
4. In **Play Console → Production**, open the draft, add release notes and
   confirm the release. In **Publishing overview**, use **Send for review**
   when shown. Check the final confirmation for publication timing. Google
   restricts managed publishing for first-time publication, so check the
   account's Publishing overview before submitting.
   [Play release steps](https://support.google.com/googleplay/android-developer/answer/9859348) ·
   [Play review and publication controls](https://support.google.com/googleplay/android-developer/answer/9859654).

This MVP displays a bundled sample programme and saves favourites locally.
Before public review, make sure screenshots, the store description and review
notes match the actual features and programme in the submitted binary.

## Recover a failed release

Check both consoles before retrying. If the store did not accept the binary,
fix the issue and rerun the failed job within the signed artifacts' 14-day
retention window. If Apple accepted the IPA and processing or assignment
timed out, wait for processing and assign the build to the TestFlight
group or select it on the App Store version in App Store Connect. If Play
accepted the bundle, select it from the artifact library in Play Console.
Use a new build number and GitHub Release for changes to the binary.
Run releases in ascending build-number order.

For a local Android release build, put `android/key.properties` in the
ignored path with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`.
Use an absolute keystore path outside the checkout. Set
`KP_ANDROID_APPLICATION_ID` to the Play package name before running
`flutter build appbundle --release`.
