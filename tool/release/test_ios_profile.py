import datetime
import os
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import patch

from ios_profile import main


class AppStoreProfileTest(unittest.TestCase):
    def setUp(self):
        self.team = "TEAM123456"
        self.bundle = "dk.example.conference"
        self.uuid = "dbcf9b4a-3d78-4c82-a401-b22482257217"
        self.profile = {
            "ApplicationIdentifierPrefix": [self.team],
            "TeamIdentifier": [self.team],
            "Name": "Conference Distribution",
            "UUID": self.uuid,
            "Entitlements": {
                "application-identifier": f"{self.team}.{self.bundle}",
                "get-task-allow": False,
            },
            "ExpirationDate": datetime.datetime.now(datetime.timezone.utc).replace(
                tzinfo=None
            ) + datetime.timedelta(days=30),
        }
        env = patch.dict(
            os.environ, {"IOS_TEAM_ID": self.team, "IOS_BUNDLE_ID": self.bundle}
        )
        env.start()
        self.addCleanup(env.stop)
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.signing_dir = Path(temp.name)

    def write_profile(self):
        (self.signing_dir / "profile.plist").write_bytes(plistlib.dumps(self.profile))

    def test_uses_store_profile_for_manual_export(self):
        self.write_profile()
        main(self.signing_dir)
        options = plistlib.loads((self.signing_dir / "ExportOptions.plist").read_bytes())
        self.assertEqual(options["method"], "app-store-connect")
        self.assertEqual(options["signingStyle"], "manual")
        self.assertEqual(options["teamID"], self.team)
        self.assertEqual(options["provisioningProfiles"], {self.bundle: self.uuid})

    def test_rejects_wrong_app(self):
        self.profile["Entitlements"]["application-identifier"] += ".other"
        self.write_profile()
        with self.assertRaisesRegex(SystemExit, "must match"):
            main(self.signing_dir)

    def test_rejects_non_store_profile(self):
        self.profile["ProvisionedDevices"] = ["device"]
        self.write_profile()
        with self.assertRaisesRegex(SystemExit, "App Store distribution"):
            main(self.signing_dir)

    def test_rejects_expired_profile(self):
        self.profile["ExpirationDate"] = datetime.datetime(2000, 1, 1)
        self.write_profile()
        with self.assertRaisesRegex(SystemExit, "expired"):
            main(self.signing_dir)
