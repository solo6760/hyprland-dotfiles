import json
import os
from pathlib import Path
from time import time
from urllib.request import urlopen


def current_temperature():
    cache_home = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
    cache = cache_home / "waybar" / "west-lafayette-weather.json"
    try:
        cached = json.loads(cache.read_text())
        if time() < cached["refresh_after"]:
            return cached["temperature"]
    except (OSError, ValueError, KeyError, TypeError):
        pass

    url = (
        "https://api.open-meteo.com/v1/forecast?latitude=40.4259&longitude=-86.9081"
        "&current=temperature_2m&temperature_unit=fahrenheit"
    )
    try:
        with urlopen(url, timeout=2) as response:
            temperature = float(json.load(response)["current"]["temperature_2m"])
        refresh_after = time() + 900
    except (OSError, ValueError, KeyError, TypeError):
        temperature = None
        refresh_after = time() + 300

    try:
        cache.parent.mkdir(parents=True, exist_ok=True)
        cache.write_text(json.dumps({"temperature": temperature, "refresh_after": refresh_after}))
    except OSError:
        pass
    return temperature


if __name__ == "__main__":
    temperature = current_temperature()
    reading = f"{temperature:.0f} °F" if temperature is not None else "Weather unavailable"
    print(json.dumps({"text": "☁", "tooltip": f"West Lafayette, IN\n{reading}"}))
