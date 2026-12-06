# KP/SK: publish translated text without a new app version

## Installed app language
The device's primary language is used until a language is picked in Settings. Unsupported device languages use English; manually saved languages, including English, override device changes. Phone language in the picker clears that override. Flag icons are local [public-domain PNGs from Flagpedia](https://flagpedia.net/download) via FlagCDN and require no network at runtime. Both Norwegian language labels use the same national flag.

## Recommended setup
Use a small, separate Django admin on Not A Hero's Coolify for editorial copy. It can reuse familiar Django/Postgres tooling, but must not depend on My KP accounts, data or the My KP server remaining online after the event. Give editors individual logins and separate editing and publishing permissions. Keep the public read-only feed at a stable HTTPS host controlled by the app owner; the URL below is an example, not a deployed service.

| Text | Source |
| --- | --- |
| App navigation, account errors, accessibility, offline messages | Bundled Flutter ARB, ship with the binary and work on first offline start. |
| Welcome copy, practical information, travel, meals, help, announcements | Editable entries in the new admin; bundled ARB/default copy as fallback. |
| Programme titles/descriptions and private My KP data | My KP; do not copy private data into the text service. If My KP adds programme translations, use those against stable item IDs. |
| EPUB and maps | Separate versioned downloads and approved bundled assets; no need to turn those into strings. |
| Store listing and release notes | App Store Connect and Google Play Console, not this feed. |

Start with the practical guide and welcome text, not all app strings. Use a short allowlist of editorial keys from the six ARBs. Only add opt-in UI text overrides later where there is a specific benefit. Do not fetch code, navigation definitions, auth instructions or raw HTML.

## Editor workflow
1. Select the event edition and language (`en`, `da`, `nb`, `nn`, `sv`, `fi`). Edit a draft in plain text, see the English source beside it, and preview the result.
2. Validate known keys, required fields and placeholder sets; limit lengths and use separately typed allowlisted HTTPS links. Review factual and safety information before publish. Keep author, time and diff in the audit history.
3. Publish one immutable revision of all locale files, then atomically move the manifest to that revision. Rollback republishes old content as a **new higher revision**. No public admin access; the app retrieves only public copy, without an account or credentials.

## Small first implementation
- A manifest like `/content/v1/kp27/manifest.json`: `schemaVersion`, `edition`, `revision`, `publishedAt` and per-locale URL and SHA-256. Keep manifest and locale files on an explicit first-party HTTPS origin; reject redirects to other origins, unknown schema, invalid values and older revisions. Give immutable files long cache lifetimes; serve the manifest with ETag/conditional requests.
- Load immediately from the last validated cache or bundled ARBs. Check at launch/resume, throttle checks (e.g. six hours), add a manual refresh, and never block startup. Stage and validate a full locale before atomically replacing cached copy. On failure retain the last good revision. No network requirement and no background-delivery guarantee; the next foreground check is enough for ordinary copy changes.
- Resolve a missing key to the selected language's bundled value, then bundled English. An intentional `nb`→`nn` substitution is not needed for editorial text. Keep previous valid editions separate, and never show a stale emergency notice as current.
- Test first launch offline, permission/unknown schema/invalid payload cases, one locale missing, non-native provided content, a failed refresh, the app opened over slow data, and rollback. Validate all published keys against the bundled allowlist in CI.
- The **first** Android/iOS release needs the fetch/cache implementation. Subsequent ordinary text edits can use the feed without a new binary. App behavior, new screens, and new remotely addressable keys still require code changes and the normal release process. See the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) and [Flutter localization guide](https://docs.flutter.dev/ui/internationalization).

[Firebase Remote Config](https://firebase.google.com/docs/remote-config/parameters) can work for a handful of settings or a manifest URL. It is not the recommended editor here: reviewers should see per-language copy, drafts, approval, edition and rollback in one place. Nothing has been deployed as part of this plan.
