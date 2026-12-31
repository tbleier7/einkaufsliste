"""Write Flutter build defines from CI environment variables without logging values."""

import argparse
import json
import os
from pathlib import Path


GROUPS = json.loads(Path(__file__).with_name("secrets.json").read_text(encoding="utf-8"))


def build_defines(values, mode):
    keys = GROUPS["flutter"]
    if set(keys) != {"SUPABASE_URL", "SUPABASE_ANON_KEY", "APP_EMAIL", "APP_PASSWORD"}:
        raise ValueError("Invalid Flutter allowlist")
    missing = [key for key in keys if not values.get(key, "").strip()]
    if missing:
        raise ValueError("Missing build configuration: " + ", ".join(missing))
    environment = {"test": "dev", "release": "prd"}[mode]
    return {**{key: values[key] for key in keys}, "APP_ENV": environment}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("test", "release"), required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    config = build_defines(os.environ, args.mode)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(config) + "\n", encoding="utf-8")
    print(f"Wrote {args.mode} build configuration; values omitted.")


if __name__ == "__main__":
    main()
