"""Validate an App Store profile and produce Xcode export settings."""

import datetime
import os
from pathlib import Path
import plistlib
import re
import sys


def main(signing_dir):
    team = os.environ["IOS_TEAM_ID"]
    bundle = os.environ["IOS_BUNDLE_ID"]
    if not re.fullmatch(r"[A-Z0-9]{10}", team):
        sys.exit("Set IOS_TEAM_ID to the Apple Developer team ID.")
    if not re.fullmatch(r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", bundle) or bundle.startswith(
        "com.example."
    ):
        sys.exit("Set IOS_BUNDLE_ID to the permanent bundle ID in App Store Connect.")

    profile = plistlib.loads((signing_dir / "profile.plist").read_bytes())
    entitlements = profile["Entitlements"]
    app_ids = [f"{prefix}.{bundle}" for prefix in profile["ApplicationIdentifierPrefix"]]
    if (
        team not in profile["TeamIdentifier"]
        or entitlements.get("application-identifier") not in app_ids
    ):
        sys.exit("The provisioning profile must match IOS_TEAM_ID and IOS_BUNDLE_ID.")
    if (
        "ProvisionedDevices" in profile
        or profile.get("ProvisionsAllDevices")
        or entitlements.get("get-task-allow")
    ):
        sys.exit("Use an App Store distribution provisioning profile.")
    expiry = profile["ExpirationDate"].replace(tzinfo=datetime.timezone.utc)
    if expiry <= datetime.datetime.now(datetime.timezone.utc):
        sys.exit("The provisioning profile has expired.")

    uuid = profile["UUID"]
    if not re.fullmatch(r"[0-9a-fA-F-]{36}", uuid):
        sys.exit("The provisioning profile UUID is invalid.")
    (signing_dir / "uuid").write_text(uuid, encoding="utf-8")
    (signing_dir / "profile-name").write_text(profile["Name"], encoding="utf-8")
    options = {
        "method": "app-store-connect",
        "signingStyle": "manual",
        "signingCertificate": "Apple Distribution",
        "teamID": team,
        "provisioningProfiles": {bundle: uuid},
    }
    (signing_dir / "ExportOptions.plist").write_bytes(plistlib.dumps(options))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
