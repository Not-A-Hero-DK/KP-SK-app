"""Validate the Flutter version and emit store build inputs."""

import argparse
import os
from pathlib import Path
import re

SEMVER = r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"


def release_info(pubspec, tag, prerelease):
    versions = re.findall(r"^version:\s*([^\s#]+)[ \t]*(?:#.*)?$", pubspec, re.M)
    pattern = rf"({SEMVER})(-beta\.[1-9][0-9]*)?\+([1-9][0-9]*)"
    match = re.fullmatch(pattern, versions[0]) if len(versions) == 1 else None
    if match is None:
        raise ValueError("Use a pubspec version like 1.2.3+45 or 1.2.3-beta.1+45.")

    version, beta, build = match.groups()
    expected_tag = f"v{version}{beta or ''}"
    if tag is not None and tag != expected_tag:
        raise ValueError(f"The release tag must match {expected_tag}.")
    if tag is not None and prerelease != bool(beta):
        raise ValueError("Set the GitHub prerelease flag only for a -beta.N tag.")
    if int(build) > 2_100_000_000:
        raise ValueError("The build number exceeds Google Play's version code limit.")
    if tag is None:
        # Reserve the first build number for the manual Play Console upload.
        return {"version": version, "build": "1", "channel": "build-only"}
    channel = "beta" if beta else "production"
    return {"version": version, "build": build, "channel": channel}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag")
    parser.add_argument("--prerelease", choices=["true", "false"])
    parser.add_argument("--build-only", action="store_true")
    parser.add_argument("--pubspec", type=Path, default=Path("pubspec.yaml"))
    args = parser.parse_args()
    if args.build_only:
        if args.tag is not None or args.prerelease is not None:
            parser.error("--build-only cannot be combined with release metadata.")
    elif not args.tag or args.prerelease is None:
        parser.error("A release requires --tag and --prerelease.")
    try:
        info = release_info(args.pubspec.read_text(), args.tag, args.prerelease == "true")
    except ValueError as error:
        parser.exit(1, f"{error}\n")

    output = "".join(f"{key}={value}\n" for key, value in info.items())
    if path := os.getenv("GITHUB_OUTPUT"):
        with open(path, "a", encoding="utf-8") as file:
            file.write(output)
    else:
        print(output, end="")


if __name__ == "__main__":
    main()
