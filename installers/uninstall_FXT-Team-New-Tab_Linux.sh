#!/bin/sh
set -eu
message() {
    printf '%s\n' "$1"
    if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && command -v zenity >/dev/null; then
        zenity --info --no-markup --title="FXT Team New Tab" --text="$1" || :
    fi
}
if ! command -v python3 >/dev/null; then
    message 'Для мастера удаления нужен Python 3.8 или новее.'
    exit 1
fi
code=0
python3 - "$0" 3<&0 <<'PY' || code=$?
import base64
import io
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

if sys.version_info < (3, 8):
    sys.exit("Для мастера удаления нужен Python 3.8 или новее.")
payload = "__WIZARD_BASE64__"
with tempfile.TemporaryDirectory(prefix="fxt-remove-") as stage:
    if payload.startswith("__"):
        wizard = Path(sys.argv[1]).resolve().parents[1] / "update/profile-setup.py"
    else:
        with zipfile.ZipFile(io.BytesIO(base64.b64decode(payload))) as archive:
            archive.extractall(stage)
        wizard = Path(stage) / "update/profile-setup.py"
    with os.fdopen(3) as user_input:
        sys.exit(subprocess.run([sys.executable, str(wizard), "--uninstall"], stdin=user_input).returncode)
PY
case "$code" in
    0) exit 0;;
    20) ;;
    *) message 'Не удалось запустить мастер удаления. Подробности в терминале.'; exit 1;;
esac
if ! details=$(python3 - 2>&1 <<'PY'
import fcntl
import json
import os
import subprocess
from pathlib import Path

root = Path.home() / ".local/share/fxtteam-new-tab"
if root.is_symlink():
    raise SystemExit("Unexpected installation link")
if not root.exists():
    print("Папка установки отсутствует.")
    raise SystemExit(0)
for name in ("extension", "extension/icons", "update", ".fxt-lock"):
    if (root / name).is_symlink():
        raise SystemExit("Unexpected link: " + name)
manifest = root / "extension/manifest.json"
if json.loads(manifest.read_text())["name"] != "FXT Team New Tab":
    raise SystemExit("Unexpected installation folder")
units = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "systemd/user"
timer = units / "fxtteam-chrome-update.timer"
service = units / "fxtteam-chrome-update.service"
lockfile = root / ".fxt-lock"
with lockfile.open("a") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    if timer.exists() or service.exists():
        updater = str(root / "update/linux.py")
        escaped = updater.replace("\\", "\\\\").replace('"', '\\"').replace("%", "%%").replace("$", "$$")
        if not service.exists() or '"' + escaped + '" check' not in service.read_text():
            raise SystemExit("Update service points to another installation")
        if timer.exists():
            subprocess.run(["systemctl", "--user", "disable", "--now", timer.name], check=True)
        for path in (timer, service):
            path.unlink(missing_ok=True)
        subprocess.run(["systemctl", "--user", "daemon-reload"], check=True)
    host = units.parent.parent / "google-chrome/NativeMessagingHosts/ru.fxtteam.newtab_update.json"
    if host.exists() and json.loads(host.read_text())["path"] == str(root / "update/linux.py"):
        host.unlink()
    files = ["extension/popup.html", "extension/popup.js", "extension/manual-update.js", "extension/installed.js",
             "update/native.cmd", "update/setup.ps1", "update/open-extensions.ps1", "update/install-help.html", "update/profile-setup.py", "extension/newtab.html", "extension/newtab.js", "update/linux.py", "update/windows.ps1",
             "update/allowed_signers", "update/repository.txt", "README.md", "extension/manifest.json"]
    files.extend(f"extension/icons/icon{size}.png" for size in (16, 32, 48, 128))
    for name in files:
        (root / name).unlink(missing_ok=True)
lockfile.unlink()
for directory in (root / "extension/icons", root / "extension", root / "update", root):
    if directory.is_dir() and not any(directory.iterdir()):
        directory.rmdir()
print("FXT Team New Tab удалено. Посторонние файлы, если они были, сохранены.")
PY
); then
    message "Не удалось завершить удаление. $details"
    exit 1
fi
message "$details"
