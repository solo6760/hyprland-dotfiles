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


def profile_client():
    return shutil.which("tlpctl") or shutil.which("powerprofilesctl")


def active_profile(client=None):
    client = client if client is not None else profile_client()
    output = ""
    if client:
        output = query(client, "get")
    if not output and shutil.which("tlp-stat"):
        output = query("tlp-stat", "-m")
    mode = output.strip().lower().split("/", 1)[0].split()
    return {"ac": "performance", "bat": "balanced"}.get(mode[0], mode[0]) if mode else ""


def read_sysfs(path):
    try:
        return path.read_text().strip()
    except OSError:
        return ""


def battery_status_sysfs():
    supply = Path("/sys/class/power_supply")
    if not supply.is_dir():
        return None
    batteries = [
        p for p in sorted(supply.iterdir())
        if read_sysfs(p / "type") == "Battery" and read_sysfs(p / "capacity")
    ]
    if not batteries:
        return {}
    bat = batteries[0]
    capacity = read_sysfs(bat / "capacity")
    raw_status = read_sysfs(bat / "status").lower()
    state_map = {
        "charging": "charging",
        "discharging": "discharging",
        "full": "fully-charged",
        "not charging": "pending-charge",
    }
    fields = {
        "power supply": "yes",
        "percentage": f"{capacity}%",
        "state": state_map.get(raw_status, raw_status or "unknown"),
    }
    power_uw = read_sysfs(bat / "power_now")
    energy_now = read_sysfs(bat / "energy_now")
    energy_full = read_sysfs(bat / "energy_full")
    if not power_uw:
        current_ua = read_sysfs(bat / "current_now")
        voltage_uv = read_sysfs(bat / "voltage_now")
        if current_ua and voltage_uv:
            try:
                power_uw = str(int(current_ua) * int(voltage_uv) // 1_000_000)
            except ValueError:
                power_uw = ""
    try:
        watts = int(power_uw) / 1_000_000 if power_uw else 0.0
    except ValueError:
        watts = 0.0
    if watts > 0:
        fields["energy-rate"] = f"{watts:.1f} W"
        if energy_now:
            try:
                now_wh = int(energy_now) / 1_000_000
                if fields["state"] == "discharging":
                    hours = now_wh / watts
                    fields["time to empty"] = f"{hours:.1f} hours"
                elif fields["state"] == "charging" and energy_full:
                    full_wh = int(energy_full) / 1_000_000
                    if full_wh > now_wh:
                        hours = (full_wh - now_wh) / watts
                        fields["time to full"] = f"{hours:.1f} hours"
            except ValueError:
                pass
    return fields


def battery_status():
    sysfs = battery_status_sysfs()
    if sysfs is not None:
        return sysfs
    output = query("upower", "-i", "/org/freedesktop/UPower/devices/DisplayDevice")
    fields = {}
    for line in output.splitlines():
        key, separator, value = line.strip().partition(":")
        if separator:
            fields[key] = value.strip()
    return fields


def render():
    client = profile_client()
    battery = battery_status()
    profile = active_profile(client)
    mode = next((label for key, label in PROFILES if profile == key), "Unavailable")
    tooltip = [f"Power mode: {mode}"]
    if not client:
        tooltip.append("Install tlp-pd or power-profiles-daemon to switch profiles")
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
    client = profile_client()
    if not client:
        notify("Install and start tlp-pd or power-profiles-daemon to switch power profiles")
        return
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    lock = Path(runtime_dir) / "waybar-power.lock"
    with lock.open("a") as handle:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        mode = active_profile(client)
        current = next((index for index, (key, _) in enumerate(PROFILES) if key == mode), -1)
        profile, label = PROFILES[(current + 1) % len(PROFILES)]
        result = subprocess.run([client, "set", profile], check=False)
        if result.returncode == 0:
            subprocess.run(["pkill", "-RTMIN+10", "-u", str(os.getuid()), "-x", "waybar"], check=False)
        else:
            notify(f"Could not switch to {label}. Check power profile service.")


if __name__ == "__main__":
    if sys.argv[1:] == ["cycle"]:
        cycle()
    else:
        print(json.dumps(render()))
