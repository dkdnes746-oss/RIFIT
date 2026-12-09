"""Prepare one local Flutter build config from a registered Firebase app."""

import argparse
import json
import plistlib
import re
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT_ID = json.loads((ROOT / ".firebaserc").read_text())["projects"]["default"]
APP_IDENTIFIER = "com.catdog7a067.catdog"


def android_config(sdk):
    project = sdk["project_info"]
    client = next(
        (
            entry
            for entry in sdk["client"]
            if entry.get("client_info", {})
            .get("android_client_info", {})
            .get("package_name")
            == APP_IDENTIFIER
        ),
        None,
    )
    if client is None:
        raise ValueError("The Android config must contain " + APP_IDENTIFIER)
    return {
        "FIREBASE_PROJECT_ID": project["project_id"],
        "FIREBASE_MESSAGING_SENDER_ID": project["project_number"],
        "FIREBASE_APP_ID": client["client_info"]["mobilesdk_app_id"],
        "FIREBASE_API_KEY": client["api_key"][0]["current_key"],
        "FIREBASE_STORAGE_BUCKET": project.get("storage_bucket", ""),
    }


def ios_config(sdk):
    if sdk["BUNDLE_ID"] != APP_IDENTIFIER:
        raise ValueError("The iOS config must use the bundle ID " + APP_IDENTIFIER)
    return {
        "FIREBASE_PROJECT_ID": sdk["PROJECT_ID"],
        "FIREBASE_MESSAGING_SENDER_ID": sdk["GCM_SENDER_ID"],
        "FIREBASE_APP_ID": sdk["GOOGLE_APP_ID"],
        "FIREBASE_API_KEY": sdk["API_KEY"],
        "FIREBASE_IOS_BUNDLE_ID": sdk["BUNDLE_ID"],
        "FIREBASE_STORAGE_BUCKET": sdk.get("STORAGE_BUCKET", ""),
    }


def build_options(platform, sdk_config):
    if platform == "android":
        options = android_config(json.loads(sdk_config))
    else:
        options = ios_config(plistlib.loads(sdk_config))

    if options["FIREBASE_PROJECT_ID"] != PROJECT_ID:
        raise ValueError("The config must belong to " + PROJECT_ID)

    sender_id = options["FIREBASE_MESSAGING_SENDER_ID"]
    if not re.fullmatch(r"\d+", sender_id) or not re.fullmatch(
        rf"1:{sender_id}:{platform}:[a-zA-Z0-9]+", options["FIREBASE_APP_ID"]
    ):
        raise ValueError("The Firebase App ID and sender ID must match the platform.")
    if not options["FIREBASE_API_KEY"].strip():
        raise ValueError("The client SDK API key is missing.")
    return options


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=("android", "ios"))
    parser.add_argument("sdk_config", type=Path)
    args = parser.parse_args()

    try:
        options = build_options(args.platform, args.sdk_config.read_bytes())
    except (KeyError, IndexError, AttributeError, TypeError, json.JSONDecodeError,
            plistlib.InvalidFileException, OSError):
        parser.error("Use the original SDK configuration file for this platform.")
    except ValueError as error:
        parser.error(str(error))

    destination = ROOT / f"firebase.{args.platform}.local.json"
    with tempfile.NamedTemporaryFile(mode="w", dir=ROOT, delete=False) as local:
        json.dump(options, local, indent=2)
        local.write("\n")
    Path(local.name).replace(destination)
    print(f"Prepared {destination.name} for {PROJECT_ID}")


if __name__ == "__main__":
    main()
