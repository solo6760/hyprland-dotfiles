import json
import os
from pathlib import Path
from time import time
from urllib.request import urlopen


WEATHER_CODES = {
    0: "Clear sky",
    1: "Mainly clear",
    2: "Partly cloudy",
    3: "Overcast",
    45: "Fog",
    48: "Rime fog",
    51: "Light drizzle",
    53: "Drizzle",
    55: "Heavy drizzle",
    56: "Light freezing drizzle",
    57: "Freezing drizzle",
    61: "Light rain",
    63: "Rain",
    65: "Heavy rain",
    66: "Light freezing rain",
    67: "Freezing rain",
    71: "Light snow",
    73: "Snow",
    75: "Heavy snow",
    77: "Snow grains",
    80: "Light rain showers",
    81: "Rain showers",
    82: "Heavy rain showers",
    85: "Light snow showers",
    86: "Heavy snow showers",
    95: "Thunderstorm",
    96: "Thunderstorm with light hail",
    99: "Thunderstorm with heavy hail",
}


def read_json(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError, TypeError):
        return {}


def fetch_json(url):
    with urlopen(url, timeout=4) as response:
        return json.load(response)


def write_json(path, payload):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(payload))
    os.replace(tmp, path)


def cache_dir():
    return Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache")) / "waybar"


def location():
    config_home = Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))
    override = read_json(config_home / "waybar" / "weather-location.json")
    try:
        latitude = float(override["latitude"])
        longitude = float(override["longitude"])
        place = str(override.get("name") or "").strip()
        return latitude, longitude, place
    except (KeyError, TypeError, ValueError):
        pass

    cache = cache_dir() / "weather-location.json"
    cached = read_json(cache)
    if time() < cached.get("refresh_after", 0):
        try:
            return float(cached["latitude"]), float(cached["longitude"]), str(cached.get("name") or "")
        except (KeyError, TypeError, ValueError):
            pass

    try:
        result = fetch_json("https://ipapi.co/json/")
        latitude = float(result["latitude"])
        longitude = float(result["longitude"])
        place = ", ".join(part for part in (result.get("city"), result.get("region_code"), result.get("country_code")) if part)
        write_json(cache, {
            "latitude": latitude,
            "longitude": longitude,
            "name": place,
            "refresh_after": time() + 86400,
        })
        return latitude, longitude, place
    except (OSError, ValueError, KeyError, TypeError):
        try:
            return float(cached["latitude"]), float(cached["longitude"]), str(cached.get("name") or "")
        except (KeyError, TypeError, ValueError):
            return None


def current_weather():
    coordinates = location()
    if coordinates is None:
        return None, "Weather unavailable", ""

    latitude, longitude, place = coordinates
    cache = cache_dir() / "weather.json"
    cached = read_json(cache)
    same_place = (
        cached.get("latitude") == latitude
        and cached.get("longitude") == longitude
    )
    if same_place and time() < cached.get("refresh_after", 0):
        return cached.get("temperature"), cached.get("condition", "Conditions unavailable"), place

    url = (
        "https://api.open-meteo.com/v1/forecast"
        f"?latitude={latitude}&longitude={longitude}"
        "&current=temperature_2m,weather_code&temperature_unit=fahrenheit"
    )
    try:
        current = fetch_json(url)["current"]
        temperature = float(current["temperature_2m"])
        condition = WEATHER_CODES.get(int(current["weather_code"]), "Unknown conditions")
        write_json(cache, {
            "latitude": latitude,
            "longitude": longitude,
            "temperature": temperature,
            "condition": condition,
            "refresh_after": time() + 900,
        })
        return temperature, condition, place
    except (OSError, ValueError, KeyError, TypeError):
        if same_place and cached.get("temperature") is not None:
            return cached.get("temperature"), f"{cached.get('condition', 'Cached')} (stale)", place
        return None, "Conditions unavailable", place


if __name__ == "__main__":
    temperature, condition, place = current_weather()
    reading = f"{temperature:.0f} °F" if temperature is not None else "Weather unavailable"
    details = [reading, condition]
    if place:
        details.append(place)
    print(json.dumps({"text": "☁", "tooltip": "\n".join(details)}))

