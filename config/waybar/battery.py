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


def power_backend():
    backends = (
        ("tlpctl", "tlp-pd.service"),
        ("powerprofilesctl", "power-profiles-daemon.service"),
    )
    fallback = None
    for binary, service in backends:
        client = shutil.which(binary)
        if not client:
            continue
        if fallback is None:
            fallback = (binary, client, service)
        if query(client, "get").strip():
            return binary, client, service
    return fallback


def available_profiles(name, client):
    if name == "powerprofilesctl":
        output = query(client, "list")
        found = set()
        for line in output.splitlines():
            stripped = line.lstrip("* ").strip()
            if stripped.endswith(":"):
                found.add(stripped[:-1])
        filtered = [entry for entry in PROFILES if entry[0] in found]
        if filtered:
            return filtered
    return PROFILES


def active_profile(backend=None):
    backend = backend or power_backend()
    output = query(backend[1], "get") if backend else ""
    if not output:
        output = query("tlp-stat", "-m")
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
    backend = power_backend()
    profile = active_profile(backend)
    mode = next((label for key, label in PROFILES if profile == key), "Unavailable")
    tooltip = [f"Power mode: {mode}"]
    if not backend:
        tooltip.append("Install power-profiles-daemon or tlp-pd to switch profiles")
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
    backend = power_backend()
    if not backend:
        notify("Install and start power-profiles-daemon or tlp-pd to switch power profiles")
        return
    name, client, service = backend
    lock = Path(os.environ["XDG_RUNTIME_DIR"]) / "waybar-power-profile.lock"
    with lock.open("a") as handle:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        profiles = available_profiles(name, client)
        mode = active_profile(backend)
        current = next((index for index, (key, _) in enumerate(profiles) if key == mode), -1)
        profile, label = profiles[(current + 1) % len(profiles)]
        result = subprocess.run([client, "set", profile], check=False)
        if result.returncode == 0:
            subprocess.run(["pkill", "-RTMIN+10", "-u", str(os.getuid()), "-x", "waybar"], check=False)
        else:
            notify(f"Could not switch to {label}. Check {service}.")


if __name__ == "__main__":
    if sys.argv[1:] == ["cycle"]:
        cycle()
    else:
        print(json.dumps(render()))
