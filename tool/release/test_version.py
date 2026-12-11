import unittest

from version import release_info


class ReleaseVersionTest(unittest.TestCase):
    def test_artifact_only_uses_the_current_build_without_store_upload(self):
        self.assertEqual(
            release_info("version: 1.0.0+6\n", None, False),
            {"version": "1.0.0", "build": "6", "channel": "build-only"},
        )

    def test_regular_release_targets_production(self):
        self.assertEqual(
            release_info("version: 1.0.0+6\n", "v1.0.0", False),
            {"version": "1.0.0", "build": "6", "channel": "production"},
        )

    def test_invalid_release_metadata_fails_before_store_access(self):
        for version, tag, prerelease in [
            ("1.0.0+6", "v1.0.1", False),
            ("1.0.0+6", "v1.0.0", True),
            ("1.0.0-beta.1+6", "v1.0.0-beta.1", True),
            ("1.0.0-beta.1+6", None, False),
            ("1.0.0+0", "v1.0.0", False),
            ("1.0.0+2100000001", "v1.0.0", False),
        ]:
            with self.subTest(version=version, tag=tag, prerelease=prerelease):
                with self.assertRaises(ValueError):
                    release_info(f"version: {version}\n", tag, prerelease)


if __name__ == "__main__":
    unittest.main()
