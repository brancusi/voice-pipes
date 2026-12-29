#!/usr/bin/env python3
"""Offline install checks on macOS. Run after DEV=1 ./build.sh. No launch, live grants or account required."""

import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
EXE = ROOT / "build/Voice Pipes.app/Contents/MacOS/VoiceTools"
INSTALLER = ROOT / "Tools/install.sh"
SKILL = Path("skills/voice-pipes/SKILL.md")


def check(home):
    home.mkdir()
    env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home), TMPDIR=str(home), VP_MODEL_HOME=str(home / "models"), PATH="/usr/bin:/bin")

    def run(*cmd, status=0):
        result = subprocess.run(cmd, env=env, cwd=home, capture_output=True, text=True, timeout=15)
        assert result.returncode == status, (cmd, result.returncode, result.stdout, result.stderr)
        return result.stdout

    def cli(*args, status=0):
        return json.loads(run(EXE, "--cli", *args, "--json", status=status))

    # Prove Foundation picked the disposable home before making any changes.
    assert Path(run(EXE, "--cli", "config", "path").strip()).resolve() == home / ".config/voice-pipes/config.toml"
    assert cli("setup", "--check", status=1)["error"]["code"] == "app_not_running"
    assert not (home / ".config/voice-pipes/config.toml").exists()
    assert (ROOT / "VERSION").read_text().strip() in run(EXE, "--cli", "--version")
    run("/bin/bash", "-n", INSTALLER)
    assert "--no-skill" in run("/bin/bash", INSTALLER, "--help")
    for flags in [("--apps-dir",), ("--version", "../bad"), ("--bin-dir", "--no-skill"), ("--unknown",)]:
        run("/bin/bash", INSTALLER, *flags, status=2)
    print("✓ setup --check stays offline, installer options and version")

    catalog = {m["id"]: m for m in cli("models", "local")["models"]}
    assert catalog["lapillus"]["task"] == "transcription" and catalog["gor"]["task"] == "speech"
    for model in catalog.values():
        assert model["locale"] == "hy-AM" and model["status"] == "Available"
        manifest = cli("models", "show", model["id"])
        assert len(manifest["revision"]) == 40 and len(manifest["files"]) >= 2
        assert all(len(f["sha256"]) == 64 for f in manifest["files"])
    damaged = home / "models" / "gor" / cli("models", "show", "gor")["revision"] / "v3"
    damaged.mkdir(parents=True)
    (damaged / "hy_AM-gor-medium.onnx").write_bytes(b"corrupt")
    assert cli("models", "show", "gor")["status"] == "Verification failed"
    assert cli("models", "install", "gor", status=2)["error"]["code"] == "install_failed"
    assert cli("voices", "--model", "gor")["voices"][0]["id"] == "gor"
    for url in ("https://example.org/untrusted", catalog["gor"]["url"] + "/../other", "file:///tmp/model"):
        assert cli("models", "install", url, status=2)["error"]["code"] == "install_failed"
        assert cli("models", "install", url, "--try", "lapillus", status=2)["error"]["code"] == "install_failed"
    assert cli("models", "install", damaged / "hy_AM-gor-medium.onnx", "--try", "piper", status=2)["error"]["code"] == "install_failed"
    assert cli("models", "local")["custom"] == []
    config = home / "armenian.toml"
    config.write_text('''
[[track]]
id = "armenian"
name = "Armenian"
[[track.step]]
type = "microphone"
[[track.step]]
type = "transcribe"
model = "lapillus"
[[track.step]]
type = "speak"
model = "gor"
voice = "gor"
''')
    assert cli("config", "check", config)["issues"] == []
    print("✓ offline Armenian catalog, URL validation, transcription and playback track")

    folder = home / "my tools"
    first = cli("install", "--dir", folder)
    assert not first["on_path"] and len(first["linked"]) == 2
    for alias in ("vp", "voicepipes"):
        assert (folder / alias).resolve() == EXE.resolve()
        assert run(folder / alias, "--version") == run(EXE, "--cli", "--version")
    assert cli("install", "--dir", folder) == first
    for filename in ("vp", "voicepipes"):
        conflict = home / f"collision-{filename}"
        conflict.mkdir()
        other = conflict / filename
        for symlink in (False, True):
            if symlink:
                other.symlink_to(home / "missing-tool")
            else:
                other.write_text("my program")
            assert cli("install", "--dir", conflict, status=1)["error"]["code"] == "exists"
            assert list(conflict.iterdir()) == [other]
            assert other.is_symlink() if symlink else other.read_text() == "my program"
            other.unlink()
    print("✓ both command aliases, custom directory, repeated install and collisions")

    claude = home / ".claude" / SKILL
    shared = home / ".agents" / SKILL
    legacy = home / ".codex" / SKILL
    bundled = run(EXE, "--cli", "agents", "print")
    assert bundled == cli("agents", "print")["skill"]
    assert bundled.startswith("---\nname: voice-pipes\n") and "vp setup --check --json" in bundled
    assert "choose_shortcut" in bundled and "vp open onboarding --step shortcut" in bundled
    assert "https://voicepipes.app/install.md" in bundled and "Reference: every block" in bundled
    status = cli("agents", "install")
    assert len(status["skill"]) == 2 and status["preserved"] == []
    assert not status["claude_session_hook"] and not (home / ".claude/settings.json").exists()
    assert claude.read_text() == shared.read_text() == bundled
    assert all(item["ownership"] == "managed" for item in cli("agents", "status")["skill"])
    legacy.parent.mkdir(parents=True)
    legacy.write_text(bundled)
    extra = legacy.with_name("my-guide.md")
    extra.write_text("my notes")
    assert cli("agents", "install") == status
    assert not legacy.exists() and extra.read_text() == "my notes"
    print("✓ matching Claude Code and Codex skills, deduplication, no automatic hook")

    claude.write_text(bundled + "\nmy edits\n")
    real = home / "synced"
    shared.parent.rename(real)
    shared.parent.symlink_to(real)
    external = real / SKILL.name
    external.write_text("shared elsewhere")
    assert {r["ownership"] for r in cli("agents")["skill"]} == {"custom", "linked"}
    assert len(cli("agents", "install")["preserved"]) == 2
    assert cli("agents", "uninstall")["removed"] == []
    assert not cli("agents")["automatic_updates"]
    assert shared.parent.is_symlink() and external.read_text() == "shared elsewhere"
    assert claude.read_text().endswith("my edits\n")
    shared.parent.unlink()
    legacy.write_text("custom legacy skill")
    cli("agents", "install")
    assert not shared.exists() and legacy.read_text() == "custom legacy skill"
    assert cli("agents")["automatic_updates"]
    legacy.unlink()
    (home / ".agents/skills").rmdir()
    (home / ".agents/skills").symlink_to(home / "elsewhere")
    cli("agents", "install")
    assert not (home / "elsewhere").exists()
    print("✓ edits, shared links, missing link targets, legacy custom copy, opt-out and opt-in")

    settings = home / ".claude/settings.json"
    settings.write_text("not JSON")
    assert cli("agents", "install", "--hook", status=1)["error"]["code"] == "claude_settings_invalid"
    assert settings.read_text() == "not JSON"
    custom = {"type": "command", "command": "my-tool agents context"}
    unrelated = {"type": "command", "command": "'/somewhere-else/vp' agents context"}
    user = {"theme": "dark", "hooks": {"SessionStart": [{"hooks": [custom, unrelated]}]}}
    settings.write_text(json.dumps(user))
    assert cli("agents", "install", "--hook")["claude_session_hook"]
    assert cli("agents", "install", "--hook")["claude_session_hook"]
    installed = json.loads(settings.read_text())
    entries = installed["hooks"]["SessionStart"]
    assert len(entries) == 2 and "my tools/vp" in entries[-1]["hooks"][0]["command"]
    entries[-1]["hooks"].append(custom)
    settings.write_text(json.dumps(installed))
    removed = cli("agents", "uninstall")
    assert removed["claude_session_hook_removed"] and removed["removed"] == []
    user["hooks"]["SessionStart"].append({"hooks": [custom]})
    assert json.loads(settings.read_text()) == user and not cli("agents")["claude_session_hook"]
    assert list(settings.parent.glob("settings.json.voice-pipes-*.bak"))
    print("✓ optional Claude hook, mixed hook entries, settings backups and malformed JSON")


if __name__ == "__main__":
    if not EXE.is_file():
        raise SystemExit("Run DEV=1 ./build.sh first.")
    with tempfile.TemporaryDirectory(prefix="vp-setup.", dir="/private/tmp") as folder:
        check(Path(folder) / "user")
