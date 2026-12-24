"""Adds or removes NotClaw's hooks in the Claude Code settings. Other hooks and settings are kept, and a backup is saved first."""
import json, os, shutil, sys, tempfile, time

folder = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
path = os.path.realpath(os.path.join(folder, "settings.json"))
binary = os.path.expanduser("~/Applications/NotClaw.app/Contents/MacOS/NotClaw")
command = f'[ ! -x "{binary}" ] || "{binary}" --hook'       # does nothing if the app was deleted
events = {"Stop": None, "Notification": "permission_prompt|elicitation_dialog", "UserPromptSubmit": None}


def ours(hook):
    return isinstance(hook, dict) and "NotClaw.app/Contents/MacOS/NotClaw" in str(hook.get("command", ""))


def without(hooks):
    out = {}
    for event, groups in hooks.items():
        kept = []
        for g in groups:
            left = [h for h in g.get("hooks", []) if not ours(h)]
            if left or len(left) == len(g.get("hooks", [])):
                kept.append({**g, "hooks": left} if "hooks" in g else g)
        if kept or not groups:
            out[event] = kept
    return out


if sys.argv[1:] not in (["add"], ["remove"]):
    sys.exit("Usage: hooks.py add | remove")
text = open(path, encoding="utf-8").read() if os.path.exists(path) else ""
try:
    settings = json.loads(text) if text.strip() else {}
    hooks = without(settings.get("hooks", {}))
except (ValueError, AttributeError, TypeError) as e:
    sys.exit(f"Couldn't understand {path}, so it was left alone: {e}")
if sys.argv[1] == "add":
    for event, matcher in events.items():
        group = {"hooks": [{"type": "command", "command": command, "timeout": 5}]}
        if matcher:
            group["matcher"] = matcher
        hooks.setdefault(event, []).append(group)
new = {**settings, "hooks": hooks}
if not hooks:
    new.pop("hooks")
if new == settings:
    print("Claude Code settings already up to date.")
    sys.exit()
os.makedirs(os.path.dirname(path), exist_ok=True)
if text:
    backup = f"{path}.before-notclaw-{time.strftime('%Y%m%d-%H%M%S')}"
    shutil.copy2(path, backup)
    print("Backed up your Claude Code settings to", backup)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
with os.fdopen(fd, "w", encoding="utf-8") as f:
    json.dump(new, f, indent=2, ensure_ascii=False)
    f.write("\n")
if text:
    shutil.copymode(path, tmp)
os.replace(tmp, path)
print("Connected to Claude Code." if sys.argv[1] == "add" else "Disconnected from Claude Code.")
