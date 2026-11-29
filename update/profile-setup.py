"""Guide the current Linux user through loading the extension in Chrome."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlencode, quote


def zenity(*args, **options):
    # GTK loads user CSS at startup. Scope it to this dialog's process.
    css = """
    window, dialog { color: white; background-color: #0f172a;
      background-image: linear-gradient(135deg, #372c4a, #1e293b, #18253a); }
    label { color: white; }
    treeview, listview, columnview, list { color: white; background-color: #18181b; }
    treeview:selected, row:selected { color: white; background-color: #384457; }
    button { color: white; background-image: none; background-color: #293343;
      border: 1px solid rgba(255,255,255,.2); border-radius: 10px; padding: 6px 12px; }
    button:hover { background-color: #39485b; }
    button.suggested-action { background-color: white; color: #0f172a; }
    button.suggested-action label { color: #0f172a; }
    """
    with tempfile.TemporaryDirectory(prefix="fxt-setup-") as config:
        for version in ("gtk-3.0", "gtk-4.0"):
            directory = Path(config) / version
            directory.mkdir()
            (directory / "gtk.css").write_text(css, encoding="utf-8")
        return subprocess.run(["zenity", *args], env={**os.environ, "XDG_CONFIG_HOME": config}, **options)


def choose(profiles, graphical, uninstall=False):
    labels = [label for key, label in profiles]
    if graphical:
        rows = ["FALSE", "all", "Все профили"]
        for index, label in enumerate(labels, 1):
            rows.extend(["TRUE" if len(profiles) == 1 else "FALSE", str(index), label])
        if not uninstall:
            rows.extend(["FALSE", "updates", "Включить ежедневные автообновления"])
        title = "Удаление FXT Team New Tab" if uninstall else "Подключение FXT Team New Tab"
        prompt = "Выберите профили для удаления расширения." if uninstall else "Файлы готовы. Выберите все профили или отметьте нужные."
        action = "Открыть Chrome для удаления" if uninstall else "Скопировать путь и открыть Chrome"
        while True:
            result = zenity(
                "--list", "--checklist", "--title=" + title, "--text=" + prompt,
                "--column=Выбор", "--column=ID", "--column=Профиль или настройка",
                "--hide-column=2", "--print-column=2", "--separator=,", "--width=520",
                "--height=360", "--ok-label=" + action, "--", *rows,
                capture_output=True, text=True)
            if result.returncode:
                return [], False
            choices = result.stdout.strip().split(",")
            selected = [p for i, p in enumerate(profiles, 1) if "all" in choices or str(i) in choices]
            if selected:
                return selected, "updates" in choices
            subprocess.run(["zenity", "--info", "--text=Выберите хотя бы один профиль."])
    if not sys.stdin.isatty():
        raise ValueError("Для выбора профилей откройте установщик в терминале или установите Zenity.")
    for index, label in enumerate(labels, 1):
        print(f"{index}. {label}")
    while True:
        answer = input("Введите номера через пробел, * для всех или Enter для выхода: ").split()
        if not answer:
            return [], False
        if answer == ["*"]:
            selected = profiles
            break
        if all(x in {str(i) for i in range(1, len(profiles) + 1)} for x in answer):
            selected = [p for i, p in enumerate(profiles, 1) if str(i) in answer]
            break
    if uninstall:
        return selected, False
    enable = input("Включить ежедневные автообновления? 1 — да, Enter — пропустить: ")
    return selected, enable.strip().casefold() in {"1", "д", "да", "y", "yes", "lf", "нуы"}


def copy_path(folder):
    commands = []
    if os.environ.get("WAYLAND_DISPLAY"):
        commands.append(["wl-copy"])
    if os.environ.get("DISPLAY"):
        commands.extend([["xclip", "-selection", "clipboard"], ["xsel", "--clipboard", "--input"]])
    for command in commands:
        if shutil.which(command[0]):
            try:
                result = subprocess.run(command, input=str(folder).encode(), timeout=3,
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                if result.returncode == 0:
                    return True
            except (OSError, subprocess.TimeoutExpired):
                continue
    return False


def confirm_cleanup(graphical):
    prompt = ("Вы удалили FXT Team New Tab во всех профилях Chrome? "
              "Удалить общие файлы расширения и расписание автообновлений?")
    if graphical:
        return zenity("--question", "--default-cancel", "--title=Полное удаление FXT Team New Tab",
                      "--text=" + prompt, "--ok-label=Удалить файлы", "--cancel-label=Оставить").returncode == 0
    return sys.stdin.isatty() and input(prompt + " 1 — удалить, Enter — оставить: ").strip() == "1"


def main(uninstall=False):
    tools = Path(__file__).resolve().parent
    folder = tools.parent / "extension"
    config = os.environ.get("CHROME_CONFIG_HOME") or os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config"
    data = Path(os.environ.get("CHROME_USER_DATA_DIR") or Path(config) / "google-chrome")
    state = data / "Local State"
    cache = json.loads(state.read_text()).get("profile", {}).get("info_cache", {}) if state.exists() else {}
    profiles = [(key, f"{entry.get('name') or key} ({key})") for key, entry in sorted(cache.items())
                if key not in ("", ".", "..", "Guest Profile", "System Profile")
                and "/" not in key and (data / key).is_dir()]
    graphical = bool(shutil.which("zenity") and (os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY")))
    chrome = shutil.which("google-chrome") or shutil.which("google-chrome-stable")
    if uninstall and not chrome:
        return 20 if confirm_cleanup(graphical) else 0
    profiles = profiles or [("Default", "Основной профиль")]
    selected, enable = choose(profiles, graphical, uninstall)
    if enable:
        result = subprocess.run([sys.executable, str(tools / "linux.py"), "enable"], capture_output=True, text=True)
        if result.returncode:
            message = "Не удалось включить автообновления. Подключение можно продолжить.\n" + result.stderr
            print(message, file=sys.stderr)
            if graphical:
                subprocess.run(["zenity", "--warning", "--no-markup", "--text", message])
    for index, (key, label) in enumerate(selected):
        if index:
            prompt = f"Следующий профиль — {label}. Завершите действия в предыдущем окне и продолжите."
            if graphical:
                if subprocess.run(["zenity", "--question", "--no-markup", "--text", prompt,
                                   "--ok-label=Продолжить", "--cancel-label=Завершить"]).returncode:
                    return
            elif input(prompt + " Enter — продолжить, 0 — завершить: ").strip() == "0":
                return
        params = {"profile": label}
        if uninstall:
            params["mode"] = "uninstall"
        else:
            params.update(folder=str(folder), copied=str(int(copy_path(folder))))
        fragment = urlencode(params, quote_via=quote)
        guide = (tools / "install-help.html").as_uri() + "#" + fragment
        if not chrome:
            raise ValueError(f"Google Chrome не найден. Откройте chrome://extensions/ и выберите папку {folder}.")
        subprocess.Popen([chrome, "--profile-directory=" + key, "--new-window", "chrome://extensions/", guide],
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)
    if uninstall and selected:
        if len(selected) == len(profiles):
            return 20 if confirm_cleanup(graphical) else 0
        message = "Завершите удаление в выбранных профилях Chrome. Общие файлы и расписание сохранены."
        if graphical:
            zenity("--info", "--text=" + message)
        elif sys.stdin.isatty():
            input(message + " Нажмите Enter для завершения.")


if __name__ == "__main__":
    try:
        sys.exit(main("--uninstall" in sys.argv[1:]))
    except (ValueError, OSError, EOFError) as error:
        sys.exit(str(error))

