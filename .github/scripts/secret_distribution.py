"""Explicit Doppler consumers for einkaufsliste. No secret values on stdout."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import urllib.request

from write_build_config import GROUPS, build_defines

PROJECT = "einkaufsliste"
REPO = "tbleier7/einkaufsliste"
FRONTEND = Path(__file__).resolve().parents[2] / "frontend"
DEFINES = FRONTEND / "dart_defines.json"
GOOGLE = FRONTEND / "android/app/google-services.json"
EDGE = GROUPS["edge"]
SHARED = ["SUPABASE_URL", "SUPABASE_ANON_KEY", *GROUPS["android"], *EDGE]


def github_keys(config):
    common = GROUPS["flutter"] + GROUPS["android"]
    release = GROUPS["signing"] + GROUPS["firebase"]
    keys = common + {"dev": [], "prd": release}[config]
    forbidden = {"SUPABASE_ACCESS_TOKEN", *EDGE, *GROUPS["development"]}
    if forbidden.intersection(keys) or set(common).intersection(release):
        raise RuntimeError("Unexpected privileged GitHub secret")
    return keys


def source_keys(config):
    return github_keys(config) + EDGE + (GROUPS["development"] if config == "dev" else [])


def command(*args, data=None):
    result = subprocess.run(args, input=data, capture_output=True, timeout=60)
    if result.returncode:
        raise RuntimeError(f"{args[0]} {args[1]} failed. Check login and permissions.")
    return result.stdout


def read_config(config, keys):
    raw = json.loads(command("doppler", "secrets", "get", *keys, "--project", PROJECT,
                             "--config", config, "--json", "--silent"))
    values = {k: raw[k]["computed"] for k in keys}
    missing = [k for k in keys if not values[k] or not values[k].strip()]
    if missing:
        raise RuntimeError("Missing: " + ", ".join(missing))
    return values


def local_files(dev):
    google = base64.b64decode(dev["GOOGLE_SERVICES_JSON_BASE64"], validate=True)
    if not isinstance(json.loads(google), dict):
        raise RuntimeError("Invalid Firebase configuration")
    defines = json.dumps(build_defines(dev, "test"), indent=2) + "\n"
    return {DEFINES: defines.encode(), GOOGLE: google}


def refresh_local():
    files = local_files(read_config("dev", github_keys("dev")))
    for path, content in files.items():
        if path.is_symlink():
            raise RuntimeError(f"Refusing symlink: {path.name}")
        with tempfile.TemporaryDirectory(prefix=".secret-import-", dir=path.parent) as temp:
            staged = Path(temp) / "config"
            staged.write_bytes(content)
            os.replace(staged, path)
        print(f"Updated {path.name}")


def validate(dev, prd):
    if dev["APP_EMAIL"].strip().casefold() == prd["APP_EMAIL"].strip().casefold():
        raise RuntimeError("Test and production accounts must be different")
    for key in SHARED:
        if dev[key] != prd[key]:
            raise RuntimeError(f"Shared value differs: {key}")
    if "KEYSTORE_BASE64" in prd:
        base64.b64decode(prd["KEYSTORE_BASE64"], validate=True)
        if json.loads(prd["FIREBASE_SERVICE_ACCOUNT_KEY"]).get("type") != "service_account":
            raise RuntimeError("Invalid Firebase service account")
    local_files(dev)


def github_names(config):
    result = command("gh", "secret", "list", "--repo", REPO, "--env", config,
                     "--json", "name")
    return {entry["name"] for entry in json.loads(result)}


def sync_github(config, values):
    for key in github_keys(config):
        command("gh", "secret", "set", key, "--repo", REPO, "--env", config,
                data=values[key].encode())
        print(f"GitHub {config}: {key} sent")


def edge_request(token, url, changes=None):
    match = re.fullmatch(r"https://([a-z]{20})\.supabase\.co/?", url)
    if not match:
        raise RuntimeError("Expected hosted Supabase project URL")
    endpoint = f"https://api.supabase.com/v1/projects/{match[1]}/secrets"
    request = urllib.request.Request(endpoint, headers={"Authorization": f"Bearer {token}",
                                    "Content-Type": "application/json"})
    if changes:
        request.data = json.dumps(changes).encode()
    with urllib.request.urlopen(request, timeout=30) as response:
        if not changes:
            return {row["name"]: row["value"] for row in json.load(response)}


def edge_changes(dev, prd):
    if set(EDGE) != {"MARKET_SORT_AI_KEY", "MARKET_SORT_AI_MODEL", "MARKET_SORT_AI_URL"}:
        raise RuntimeError("Invalid Edge allowlist")
    current = edge_request(dev["SUPABASE_ACCESS_TOKEN"], prd["SUPABASE_URL"])
    return [{"name": key, "value": prd[key]} for key in EDGE
            if current.get(key) != hashlib.sha256(prd[key].encode()).hexdigest()]


def run(action):
    if action == "local":
        refresh_local()
        return
    configs = ("dev", "prd")
    if action == "show":
        for c in configs:
            print(f"GitHub {c}:", ", ".join(github_keys(c)))
        print("Supabase:", ", ".join(EDGE))
        print("Local: dev Flutter and Android. CLI/MCP: SUPABASE_ACCESS_TOKEN")
        return
    dev_keys = source_keys("dev") if action != "dev" else github_keys("dev") + EDGE
    prd_keys = source_keys("prd") if action != "dev" else SHARED + ["APP_EMAIL"]
    dev = read_config("dev", dev_keys)
    prd = read_config("prd", prd_keys)
    validate(dev, prd)
    print("Doppler: shared values match, accounts distinct")
    targets = [action] if action in configs else configs
    changes = edge_changes(dev, prd) if "prd" in targets else []
    errors = []
    for c in targets:
        if action != "check":
            sync_github(c, dev if c == "dev" else prd)
        names = github_names(c)
        expected = set(github_keys(c))
        if expected - names:
            errors.append(f"GitHub {c} missing: " + ", ".join(sorted(expected - names)))
        print(f"GitHub {c}: {len(names & expected)}/{len(expected)} names present")
        if names - expected:
            print("Additional names (untouched):", ", ".join(sorted(names - expected)))
    if changes and action != "check":
        edge_request(dev["SUPABASE_ACCESS_TOKEN"], prd["SUPABASE_URL"], changes)
        changes = edge_changes(dev, prd)
    if changes:
        errors.append("Supabase differs: " + ", ".join(item["name"] for item in changes))
    elif "prd" in targets:
        print("Supabase: all three digests match")
    if action == "check":
        for path, content in local_files(dev).items():
            if not path.exists() or json.loads(path.read_bytes()) != json.loads(content):
                errors.append(f"Refresh {path.name}")
    if errors:
        raise RuntimeError("; ".join(errors))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["show", "local", "check", "sync", "dev", "prd"])
    try:
        run(parser.parse_args().action)
    except RuntimeError as error:
        raise SystemExit(str(error)) from None
    except Exception as error:
        raise SystemExit(f"Distribution failed ({type(error).__name__}). Values omitted.") from None
