set windows-shell := ["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command"]

default:
    @just --list

# Windows-Werkzeuge und Projekt einrichten; beliebig wiederholbar.
setup:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 setup

# Nur die browserlose Penpot-CLI installieren.
penpot-setup:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/penpot/setup.ps1

# Werkzeugliste, Schema oder Aufruf mit JSON-Datei.
penpot $tool="list" $input_file="":
    @node.exe scripts/penpot/cli.mjs $env:tool $env:input_file

# Diagnose ohne Installation.
doctor:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 doctor

deps:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 deps

codegen:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 codegen

analyze:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 analyze

test:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 test

devices:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 devices

# Den von setup angelegten Android-Emulator starten.
emulator:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 emulator

run $device:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 run -Device $env:device

# Live-Backend, genau ein Android-Geraet.
acceptance $device:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/dev.ps1 acceptance -Device $env:device

secrets:
    @python .github/scripts/secret_distribution.py show

secrets-check:
    @python .github/scripts/secret_distribution.py check

secrets-local:
    @python .github/scripts/secret_distribution.py local

secrets-sync:
    @python .github/scripts/secret_distribution.py sync

secrets-sync-dev:
    @python .github/scripts/secret_distribution.py dev

secrets-sync-prd:
    @python .github/scripts/secret_distribution.py prd

codex:
    @powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/supabase-tools.ps1 codex
