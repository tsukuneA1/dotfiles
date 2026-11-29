#!/usr/bin/env python3
"""Apply shared preferences without copying credentials or machine state."""

import argparse
import copy
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tomllib

REPO = Path(__file__).resolve().parent.parent
BASH_BEGIN = "# dotfiles: begin exec-fish"
BASH_END = "# dotfiles: end exec-fish"
CODEX_TRACE_EVENTS = ("UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop", "Interrupt")


def merge_json(current, shared):
    result = copy.deepcopy(current)
    for key, value in shared.items():
        if isinstance(value, dict) and isinstance(result.get(key), dict):
            result[key] = merge_json(result[key], value)
        else:
            result[key] = copy.deepcopy(value)
    return result


def merge_codex(current, shared):
    """Update root preferences and selected tables, retaining machine state."""
    original = tomllib.loads(current)
    expected = copy.deepcopy(original)
    root = {k: v for k, v in shared.items() if not isinstance(v, dict)}
    tables = {k: v for k, v in shared.items() if isinstance(v, dict)}
    expected.update(root)
    for table, values in tables.items():
        expected.setdefault(table, {}).update(copy.deepcopy(values))
    lines = current.splitlines(keepends=True)

    def literal(value):
        if isinstance(value, dict):
            return "{ " + ", ".join(f"{json.dumps(k)} = {literal(v)}" for k, v in value.items()) + " }"
        if isinstance(value, (str, bool, int)):
            return json.dumps(value, ensure_ascii=False)
        raise ValueError("Unsupported shared TOML value")

    for table, values in [("", root), *tables.items()]:
        if not values:
            continue
        headers = [i for i, line in enumerate(lines) if line.lstrip().startswith("[")]
        if table:
            matches = [i for i in headers if re.fullmatch(r"\[" + re.escape(table) + r"\]\s*(?:#.*)?", lines[i].strip())]
            if matches:
                start = matches[0] + 1
            else:
                lines.append(f"\n[{table}]\n")
                start = len(lines)
        else:
            start = 0
        end = next((i for i in headers if i >= start), len(lines))
        keys = "|".join(re.escape(k) for k in values)
        pattern = re.compile(r"^\s*(?:" + keys + r")\s*=")
        retained = [line for line in lines[start:end] if not pattern.match(line)]
        rendered = [f"{key} = {literal(value)}\n" for key, value in values.items()]
        lines[start:end] = rendered + retained
    result = "".join(lines)
    if tomllib.loads(result) != expected:
        raise ValueError("Cannot safely merge this Codex config; no files changed")
    return result


def merge_bashrc(current, snippet):
    """Maintain one fish launcher block while retaining local bash setup."""
    if current.count(BASH_BEGIN) != current.count(BASH_END) or current.count(BASH_BEGIN) > 1:
        raise ValueError("Cannot safely merge this bashrc; no files changed")
    if BASH_BEGIN in current:
        pattern = re.compile(r"(?m)^" + re.escape(BASH_BEGIN) + r"\n.*?^" + re.escape(BASH_END) + r"\n?", re.S)
        current, count = pattern.subn("", current)
        if count != 1:
            raise ValueError("Cannot safely merge this bashrc; no files changed")
    prefix = current.rstrip("\n")
    return (prefix + "\n\n" if prefix else "") + snippet.rstrip("\n") + "\n"


def merge_codex_trace_hooks(current, command):
    """Add our telemetry hooks without changing other tools' hooks."""
    result = copy.deepcopy(current)
    hooks = result.setdefault("hooks", {})
    if not isinstance(hooks, dict):
        raise ValueError("Cannot safely merge Codex hooks")
    for event in CODEX_TRACE_EVENTS:
        groups = hooks.get(event, [])
        if not isinstance(groups, list):
            raise ValueError("Cannot safely merge Codex hooks")
        retained = []
        for group in groups:
            if not isinstance(group, dict) or not isinstance(group.get("hooks"), list):
                raise ValueError("Cannot safely merge Codex hooks")
            if not all(isinstance(item, dict) for item in group["hooks"]):
                raise ValueError("Cannot safely merge Codex hooks")
            remaining = [item for item in group["hooks"]
                         if "codex-trace-hook.py" not in str(item.get("command", ""))]
            if remaining:
                retained.append({**group, "hooks": remaining})
        retained.append({"hooks": [{"type": "command", "command": command, "timeout": 3}]})
        hooks[event] = retained
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--home", type=Path, default=Path.home(), help="Target home (for preview/testing)")
    parser.add_argument("--skip-integrations", action="store_true", help="Apply preferences only")
    parser.add_argument("--shell-only", action="store_true", help="Apply only bash and fish configuration")
    parser.add_argument("--codex-traces-only", action="store_true", help="Apply only Codex trace telemetry")
    parser.add_argument("--observability", action="store_true", help="Enable local telemetry exporters")
    args = parser.parse_args()
    if args.shell_only and (args.observability or args.codex_traces_only):
        parser.error("--shell-only cannot be combined with observability options")
    observability = args.observability or args.codex_traces_only
    home = args.home.expanduser().resolve()
    if not (args.skip_integrations or args.shell_only or args.codex_traces_only) and home != Path.home().resolve():
        parser.error("Use --skip-integrations with an alternate --home")
    if not (args.skip_integrations or args.shell_only or args.codex_traces_only) and not shutil.which("herdr"):
        parser.error("Install Herdr first: https://herdr.dev/docs/install/")

    claude = home / ".claude/settings.json"
    codex = home / ".codex/config.toml"
    bashrc = home / ".bashrc"
    # Respect XDG_CONFIG_HOME for the real user; alternate homes are isolated.
    config_home = Path(os.environ.get("XDG_CONFIG_HOME", str(home / ".config"))) if home == Path.home().resolve() else home / ".config"
    herdr = config_home / "herdr/config.toml"
    fish = config_home / "fish/config.fish"
    nvim_init = config_home / "nvim/init.lua"
    nvim_python_snippets = config_home / "nvim/snippets/python.json"
    nvim_cpp_snippets = config_home / "nvim/snippets/cpp.json"
    # Validate everything before touching the real configuration.
    changes = {}
    links = []
    if not args.codex_traces_only:
        bashrc_current = bashrc.read_text() if bashrc.exists() else ""
        changes[bashrc] = merge_bashrc(bashrc_current, (REPO / "bash/exec-fish.bash").read_text())
        links.append((fish, REPO / "fish/config.fish"))
    if not args.shell_only:
        codex_current = codex.read_text() if codex.exists() else ""
        codex_shared = {} if args.codex_traces_only else tomllib.loads((REPO / "codex/config.toml").read_text())
        if observability:
            codex_shared.update(tomllib.loads((REPO / "observability/codex.config.toml").read_text()))
        changes[codex] = merge_codex(codex_current, codex_shared)
    if not (args.shell_only or args.codex_traces_only):
        claude_current = json.loads(claude.read_text()) if claude.exists() else {}
        claude_shared = json.loads((REPO / "claude/settings.json").read_text())
        if args.observability:
            claude_shared = merge_json(claude_shared, json.loads((REPO / "observability/claude.settings.json").read_text()))
        herdr_source = REPO / "herdr/config.toml"
        tomllib.loads(herdr_source.read_text())
        changes[claude] = json.dumps(merge_json(claude_current, claude_shared), ensure_ascii=False, indent=2) + "\n"
        links.append((herdr, herdr_source))
        links.append((nvim_init, REPO / "nvim/init.lua"))
        links.append((nvim_python_snippets, REPO / "nvim/snippets/python.json"))
        links.append((nvim_cpp_snippets, REPO / "nvim/snippets/cpp.json"))
    codex_hooks = home / ".codex/hooks.json"
    trace_command = "python3 " + shlex.quote(str(REPO / "scripts/codex-trace-hook.py"))
    if observability:
        current_hooks = json.loads(codex_hooks.read_text()) if codex_hooks.exists() else {}
        merge_codex_trace_hooks(current_hooks, trace_command)
    backup = home / ".local/state/dotfiles/backups" / datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S.%fZ")

    def save(path):
        if path.exists():
            backup.mkdir(parents=True, exist_ok=True, mode=0o700)
            target = backup / (str(path).replace("/", "__").lstrip("_"))
            if target.exists():
                return
            shutil.copy2(path, target)
            target.chmod(0o600)

    for path, content in changes.items():
        if path.exists() and path.read_text() == content:
            print(f"Unchanged: {path}")
            continue
        save(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        print(f"Applied: {path}")
    for target, source in links:
        if target.is_symlink() and target.resolve() == source:
            continue
        save(target)
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists() or target.is_symlink():
            target.unlink()
        target.symlink_to(source)
        print(f"Linked: {target}")

    if not (args.skip_integrations or args.shell_only or args.codex_traces_only):
        # Let Herdr generate version-appropriate hooks and paths on each machine.
        for path in [claude, codex, codex_hooks,
                     home / ".claude/hooks/herdr-agent-state.sh",
                     home / ".codex/herdr-agent-state.sh"]:
            save(path)
        for agent in ("claude", "codex"):
            subprocess.run(["herdr", "integration", "install", agent], check=True)
    if observability:
        current_hooks = json.loads(codex_hooks.read_text()) if codex_hooks.exists() else {}
        configured_hooks = json.dumps(merge_codex_trace_hooks(current_hooks, trace_command),
                                      ensure_ascii=False, indent=2) + "\n"
        if not codex_hooks.exists() or codex_hooks.read_text() != configured_hooks:
            save(codex_hooks)
            codex_hooks.parent.mkdir(parents=True, exist_ok=True)
            codex_hooks.write_text(configured_hooks)
            print(f"Applied: {codex_hooks}")
    if backup.exists():
        print(f"Backups: {backup}")


if __name__ == "__main__":
    main()
