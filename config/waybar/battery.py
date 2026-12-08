import fcntl
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

PROFILES = [
    ("power-saver", "Battery Saver"),
    ("balanced", "Balanced"),
    ("performance", "Performance"),
]


def query(*args):
    try:
        return subprocess.check_output(
            args, text=True, timeout=2, stderr=subprocess.DEVNULL,
            env={**os.environ, "LC_ALL": "C"},
        )
    except (OSError, subprocess.SubprocessError):
        return ""


def active_profile():
    output = query("tlpctl", "get") or query("tlp-stat", "-m")
    mode = output.strip().lower().split("/", 1)[0].split()
    return {"ac": "performance", "bat": "balanced"}.get(mode[0], mode[0]) if mode else ""


def battery_status():
    output = query("upower", "-i", "/org/freedesktop/UPower/devices/DisplayDevice")
    fields = {}
    for line in output.splitlines():
        key, separator, value = line.strip().partition(":")
        if separator:
            fields[key] = value.strip()
    return fields


def render():
    battery = battery_status()
    profile = active_profile()
    mode = next((label for key, label in PROFILES if profile == key), "Unavailable")
    tooltip = [f"Power mode: {mode}"]
    if not shutil.which("tlpctl"):
        tooltip.append("Install tlp-pd to switch profiles")
    css = "missing"
    text = "󰂑"
    if battery.get("power supply") == "yes" and battery.get("percentage"):
        percentage = battery["percentage"]
        status = battery.get("state", "unknown")
        icon = "󰂄" if status in {"charging", "fully-charged", "pending-charge"} else "󰁹"
        text = f"{icon} {percentage}"
        css = status
        if status == "discharging" and float(percentage.rstrip("%")) <= 25:
            css = "low"
        tooltip.append(f"Battery: {percentage} · {status.replace('-', ' ').capitalize()}")
        if status == "discharging" and battery.get("energy-rate"):
            tooltip.append(f"Battery drain: {battery['energy-rate']}")
        for key in ("time to empty", "time to full"):
            if key in battery:
                tooltip.append(f"{key.capitalize()}: {battery[key]}")
    else:
        tooltip.append("No battery detected")
    return {"text": text, "tooltip": "\n".join(tooltip), "class": css}


def notify(message):
    subprocess.run(
        ["hyprctl", "notify", "3", "4000", "rgb(f7768e)", message],
        check=False,
    )


def cycle():
    client = shutil.which("tlpctl")
    if not client:
        notify("Install and start tlp-pd to switch power profiles")
        return
    lock = Path(os.environ["XDG_RUNTIME_DIR"]) / "waybar-tlp.lock"
    with lock.open("a") as handle:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        mode = active_profile()
        current = next((index for index, (key, _) in enumerate(PROFILES) if key == mode), -1)
        profile, label = PROFILES[(current + 1) % len(PROFILES)]
        result = subprocess.run([client, "set", profile], check=False)
        if result.returncode == 0:
            subprocess.run(["pkill", "-RTMIN+10", "-u", str(os.getuid()), "-x", "waybar"], check=False)
        else:
            notify(f"Could not switch to {label}. Check tlp-pd.service.")


if __name__ == "__main__":
    if sys.argv[1:] == ["cycle"]:
        cycle()
    else:
        print(json.dumps(render()))
