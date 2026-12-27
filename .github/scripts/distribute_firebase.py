"""Upload privately without exposing Firebase's signed binary URL in CI output."""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def failure_category(output):
    """Only return fixed labels, even if an error includes a signed URL."""
    try:
        response = json.loads(output)
    except ValueError:
        return "unknown"
    message = response.get("error") if isinstance(response, dict) else None
    if isinstance(message, str):
        for marker, category in (
            ("Failed to authenticate", "authentication"),
            ("HTTP Error: 403", "access denied"),
            ("App Distribution could not find your app", "app lookup"),
            ("Failed to upload release", "binary upload"),
            ("Failed to distribute", "tester distribution"),
        ):
            if marker in message:
                return category
    return "unknown"


def distribute(apk):
    keys = ("FIREBASE_APP_ID", "FIREBASE_SERVICE_ACCOUNT_KEY")
    missing = [key for key in keys if not os.environ.get(key, "").strip()]
    if missing:
        print("Missing Firebase configuration: " + ", ".join(missing), file=sys.stderr)
        return 1
    firebase = shutil.which("firebase")
    if not firebase:
        print("Firebase CLI is not installed.", file=sys.stderr)
        return 1
    try:
        credentials = json.loads(os.environ["FIREBASE_SERVICE_ACCOUNT_KEY"])
        if not isinstance(credentials, dict) or credentials.get("type") != "service_account":
            raise ValueError()
    except (ValueError, TypeError):
        print("Firebase service-account configuration is invalid.", file=sys.stderr)
        return 1

    with tempfile.TemporaryDirectory(
        prefix="firebase-private-", dir=os.environ.get("RUNNER_TEMP")
    ) as directory:
        credential_file = Path(directory) / "service-account.json"
        credential_file.write_text(json.dumps(credentials), encoding="utf-8")
        credential_file.chmod(0o600)
        env = os.environ.copy()
        env.pop("FIREBASE_SERVICE_ACCOUNT_KEY", None)
        env.pop("FIREBASE_TOKEN", None)
        env["GOOGLE_APPLICATION_CREDENTIALS"] = str(credential_file)
        try:
            result = subprocess.run(
                [
                    firebase, "appdistribution:distribute", str(apk),
                    "--app", os.environ["FIREBASE_APP_ID"].strip(),
                    "--groups", "internal",
                    "--release-notes", "Build " + os.environ.get("BUILD_NUMBER", "local"),
                    "--non-interactive", "--json",
                ],
                env=env, capture_output=True, text=True, timeout=600,
            )
        except (OSError, subprocess.TimeoutExpired):
            print("Firebase upload could not finish; private CLI output withheld.", file=sys.stderr)
            return 1

    # Both success and error output can contain credential-bearing download URLs.
    # Never forward stdout/stderr or export the raw response as an Actions output.
    if result.returncode:
        category = failure_category(result.stdout)
        print(f"Firebase upload failed ({category}). Private CLI output withheld.", file=sys.stderr)
        return 1
    print("APK distributed to Firebase internal testers. No binary URL published.")
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    sys.exit(distribute(parser.parse_args().apk))
