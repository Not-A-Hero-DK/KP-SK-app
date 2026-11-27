import unittest

from version import release_info


class ReleaseVersionTest(unittest.TestCase):
    def test_bootstrap_uses_the_pubspec_without_a_github_release(self):
        self.assertEqual(
            release_info("version: 1.2.3-beta.2+46\n", None, False),
            {"version": "1.2.3", "build": "1", "channel": "build-only"},
        )

    def test_stable_and_prerelease_use_store_compatible_versions(self):
        self.assertEqual(
            release_info("version: 1.2.3+45\n", "v1.2.3", False),
            {"version": "1.2.3", "build": "45", "channel": "production"},
        )
        self.assertEqual(
            release_info("version: 1.2.3-beta.2+46\n", "v1.2.3-beta.2", True),
            {"version": "1.2.3", "build": "46", "channel": "beta"},
        )

    def test_invalid_release_metadata_fails_before_store_access(self):
        for version, tag, beta in [
            ("1.2.3+45", "v1.2.4", False),
            ("1.2.3-beta.2+46", "v1.2.3-beta.2", False),
            ("1.2.3+46", "v1.2.3", True),
            ("1.2.3+0", "v1.2.3", False),
            ("1.2.3+2100000001", "v1.2.3", False),
        ]:
            with self.subTest(version=version, tag=tag, beta=beta):
                with self.assertRaises(ValueError):
                    release_info(f"version: {version}\n", tag, beta)


if __name__ == "__main__":
    unittest.main()
