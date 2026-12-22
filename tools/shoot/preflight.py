"""Check the machine is camera-ready before a shoot on the real desktop.

    python tools/shoot/preflight.py

Prints every problem found; exit code 1 if any. shoot.py runs this first and stops on a
failure unless --force. It only *reports*: it never closes your apps or changes settings.
"""
import subprocess
import sys
import winreg
from pathlib import Path

HERE = Path(__file__).parent
CHATTY = {  # process name -> why it matters on camera
    "discord.exe": "Discord (taskbar badge, message toasts)",
    "slack.exe": "Slack (badge, toasts)",
    "ms-teams.exe": "Teams (badge, toasts)", "teams.exe": "Teams (badge, toasts)",
    "whatsapp.exe": "WhatsApp (toasts)", "whatsapp.root.exe": "WhatsApp (toasts)",
    "telegram.exe": "Telegram (toasts)", "signal.exe": "Signal (toasts)",
    "olk.exe": "Outlook (mail toasts)", "outlook.exe": "Outlook (mail toasts)",
    "steamwebhelper.exe": "Steam (friend activity pop-ups)",
}


def running():
    out = subprocess.run(["tasklist", "/FO", "CSV", "/NH"], capture_output=True, text=True).stdout
    return {line.split('","')[0].strip('"').lower() for line in out.splitlines() if line}


def reg(path, name):
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, path) as k:
            return winreg.QueryValueEx(k, name)[0]
    except OSError:
        return None


def checks():
    problems, notes = [], []
    procs = running()
    for exe, why in CHATTY.items():
        if exe in procs:
            problems.append(f"Quit {why}: it's running")
    if reg(r"Software\Microsoft\Windows\CurrentVersion\Notifications\Settings",
           "NOC_GLOBAL_SETTING_TOASTS_ENABLED") != 0:
        notes.append("Turn on Do Not Disturb (Win+N, bell icon). Windows doesn't expose a "
                     "reliable flag for it, so this can't be verified; check it by eye")
    if reg(r"Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced", "HideIcons") != 1:
        problems.append("Hide desktop icons: right-click the desktop -> View -> Show desktop icons")
    if "obs64.exe" not in procs:
        problems.append("Start OBS (with Tools -> WebSocket Server Settings -> Enable ticked)")
    else:
        try:
            sys.path.insert(0, str(HERE))
            from obs_rec import ensure_setup
            c = ensure_setup()
            if c.get_record_status().output_active:
                problems.append("OBS is already recording")
        except Exception as e:  # noqa: BLE001
            problems.append(f"OBS websocket: {e}")
    out = subprocess.run(["powershell", "-NoProfile", "-Command",
                          "(Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\").CommandLine"],
                         capture_output=True, text=True).stdout
    if "desktop-moon" in out and "--editor" not in out.split("desktop-moon")[0][-200:]:
        problems.append("Focus Fox is already running: close it so the shoot starts from the splash")
    if not (HERE / "fixture").exists():
        problems.append("No filming save yet: decorate the den, then `python tools/shoot/save.py snapshot`")
    notes.append("Your wallpaper and the taskbar's pinned apps will be on camera: happy with both?")
    return problems, notes


if __name__ == "__main__":
    problems, notes = checks()
    for p in problems:
        print("  [fix]  ", p)
    for n in notes:
        print("  [check]", n)
    if not problems:
        print("  ready to shoot")
    sys.exit(1 if problems else 0)
