"""Verify the upload boundary never forwards Firebase output to public CI logs."""

import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch


spec = importlib.util.spec_from_file_location(
    "distribute_firebase", Path(__file__).with_name("distribute_firebase.py")
)
upload = importlib.util.module_from_spec(spec)
spec.loader.exec_module(upload)


class PrivateFirebaseUploadTest(unittest.TestCase):
    def test_only_fixed_failure_categories_are_public(self):
        for message, category in (
            ("Failed to authenticate, have you run firebase login?", "authentication"),
            ("App Distribution could not find your app", "app lookup"),
            ("Failed to upload release. HTTP Error: 403", "access denied"),
            ("Failed to upload release.", "binary upload"),
            ("unexpected response", "unknown"),
        ):
            with self.subTest(category=category):
                output = json.dumps({"error": message + " https://private.invalid/?key=secret"})
                self.assertEqual(upload.failure_category(output), category)
        self.assertEqual(upload.failure_category("private non-JSON output"), "unknown")

    def test_signed_download_url_and_credentials_never_reach_output(self):
        for exit_code in (0, 1):
            with self.subTest(exit_code=exit_code):
                stdout = io.StringIO()
                stderr = io.StringIO()
                credentials = {"type": "service_account", "private_key": "dummy-private"}
                credential_paths = []

                def firebase_run(command, **kwargs):
                    self.assertEqual(command[command.index("--app") + 1], "dummy-app")
                    credential_file = Path(
                        kwargs["env"]["GOOGLE_APPLICATION_CREDENTIALS"]
                    )
                    self.assertEqual(json.loads(credential_file.read_text()), credentials)
                    credential_paths.append(credential_file)
                    return subprocess.CompletedProcess(
                        command,
                        exit_code,
                        stdout="https://example.invalid/private.apk?token=dummy-download",
                        stderr="dummy-private diagnostic",
                    )

                with patch.dict(
                    os.environ,
                    {
                        "FIREBASE_APP_ID": " dummy-app\r\n",
                        "FIREBASE_SERVICE_ACCOUNT_KEY": json.dumps(credentials),
                    },
                ), patch.object(upload.shutil, "which", return_value="firebase"), patch.object(
                    upload.subprocess, "run", side_effect=firebase_run
                ), contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
                    result = upload.distribute(Path("app-release.apk"))

                self.assertEqual(result, exit_code)
                output = stdout.getvalue() + stderr.getvalue()
                self.assertNotIn("dummy-download", output)
                self.assertNotIn("dummy-private", output)
                self.assertNotIn("private.apk", output)
                self.assertTrue(credential_paths)
                self.assertTrue(all(not path.exists() for path in credential_paths))


if __name__ == "__main__":
    unittest.main()
