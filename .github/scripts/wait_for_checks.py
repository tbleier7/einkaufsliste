"""Gate private distribution while the signed APK stays on the build runner."""

import json
import os
import subprocess
import time


REQUIRED = {"integration_test", "checks-0", "checks-1"}


def ready(jobs):
    passed = set()
    for job in jobs:
        name = job["name"]
        if name not in REQUIRED or job["status"] != "completed":
            continue
        if job["conclusion"] != "success":
            raise SystemExit(f"{name} did not pass. Distribution blocked.")
        passed.add(name)
    return passed == REQUIRED


def main():
    # Latest includes successful jobs retained when retrying failed jobs.
    endpoint = (
        f"repos/{os.environ['GITHUB_REPOSITORY']}/actions/runs/"
        f"{os.environ['GITHUB_RUN_ID']}/jobs?filter=latest&per_page=100"
    )
    for _ in range(240):
        response = subprocess.check_output(["gh", "api", endpoint], timeout=30)
        if ready(json.loads(response)["jobs"]):
            return
        time.sleep(10)
    raise SystemExit("Required checks did not finish in time.")


if __name__ == "__main__":
    main()
