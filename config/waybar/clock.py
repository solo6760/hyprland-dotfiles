import calendar
import json
from datetime import datetime


def format_clock(now):
    day = now.day
    suffix = "th"
    if not 11 <= day % 100 <= 13:
        suffix = {1: "st", 2: "nd", 3: "rd"}.get(day % 10, "th")
    time = now.strftime("%I:%M %p").lstrip("0")
    return f"{now:%a, %b} {day}{suffix} {time}"


def format_calendar(now):
    weeks = calendar.Calendar(firstweekday=calendar.SUNDAY).monthdayscalendar(
        now.year, now.month
    )
    headings = "Su Mo Tu We Th Fr Sa"
    left = [f"{now.year:^{len(headings)}}", headings]
    for week in weeks:
        days = []
        for day in week:
            cell = f"{day:2} " if day else "   "
            if day == now.day:
                number = f" {day} " if day < 10 else str(day)
                highlight = f'<span background="#ffffff" foreground="#1a1b26">{number}</span>'
                cell = highlight + " " * (3 - len(number))
            days.append(cell)
        left.append("".join(days[:-1]) + days[-1].removesuffix(" "))

    right = [
        "",
        f"{now:%A}",
        f"{now:%B}",
        f'<span size="14pt" weight="bold" foreground="#7aa2f7">{now.day}</span>',
    ]
    lines = [
        row + "   " + right[index] if index < len(right) else row
        for index, row in enumerate(left)
    ]
    return '<span font_family="JetBrainsMono Nerd Font Mono" size="10pt">' + "\n".join(lines) + "</span>"


if __name__ == "__main__":
    import sys
    import time

    def emit():
        now = datetime.now()
        print(json.dumps({"text": format_clock(now), "tooltip": format_calendar(now)}), flush=True)
        return now

    now = emit()
    if "--watch" in sys.argv[1:]:
        while True:
            sleep_for = max(1.0, 60.0 - now.second - now.microsecond / 1_000_000)
            time.sleep(sleep_for)
            now = emit()
