# Repository instructions

- Do not push commits directly to `main`. Use a branch and a pull request.
- Every app version release must have a release PR targeting `main` (for example
  `release/1.0.0`, titled “Release 1.0.0”). Summarize user-facing features,
  changes, fixes, and verification relative to the build that actually shipped.
- Merge the release PR before tagging. Creating a PR, merging a PR, and
  publishing the matching stable GitHub Release are separate steps. Do not
  publish a release or submit a store build unless requested.
- Store release automation ships to production only. Keep iOS distribution
  disabled until App Store Connect and signing are ready.
