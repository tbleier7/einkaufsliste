"""Write Flutter build defines from CI environment variables without logging values."""

import argparse
import json
import os
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("test", "release"), required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    keys = ["SUPABASE_URL", "SUPABASE_ANON_KEY"]
    prefix = "TEST" if args.mode == "test" else "HOUSEHOLD"
    keys.extend([f"{prefix}_EMAIL", f"{prefix}_PASSWORD"])
    missing = [key for key in keys if not os.environ.get(key)]
    if missing:
        parser.exit(1, "Missing build configuration: " + ", ".join(missing) + "\n")

    config = {key: os.environ[key] for key in keys}
    if args.mode == "test":
        # App session recovery must use the same isolated account as test seeds.
        config["HOUSEHOLD_EMAIL"] = config["TEST_EMAIL"]
        config["HOUSEHOLD_PASSWORD"] = config["TEST_PASSWORD"]

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(config) + "\n", encoding="utf-8")
    print(f"Wrote {args.mode} build configuration; values omitted.")


if __name__ == "__main__":
    main()
