from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from s7aba.models import Hour

TZ = ZoneInfo("Africa/Tunis")


def day(date="2026-12-03", **overrides):
    """24 hours of a calm, sunny 17 °C day; override fields with constants or
    callables taking the hour (0-23)."""
    base = dict(temperature=17.0, humidity=55.0, wind=8.0, gust=15.0,
                precipitation=0.0, precipitation_probability=5.0, uv=4.0,
                cloud=10.0, weather_code=0)
    base.update(overrides)
    start = datetime.fromisoformat(date).replace(tzinfo=TZ)
    hours = []
    for i in range(24):
        vals = {k: (v(i) if callable(v) else v) for k, v in base.items()}
        daylight = 7 <= i < 17
        rad = vals.pop("radiation", None)
        if rad is None:
            rad = 500.0 * max(0.0, 1 - abs(i - 12) / 5) if daylight else 0.0
        uv = vals.pop("uv")
        if uv is not None and not daylight:
            uv = 0.0
        hours.append(Hour(time=start + timedelta(hours=i), radiation=rad,
                          is_day=daylight, uv=uv, sources=["open_meteo", "met_norway"],
                          **vals))
    return hours
