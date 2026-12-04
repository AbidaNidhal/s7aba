"""Blend INM's official forecast into the MET Norway hourly series.

INM gives 3 time slots a day (00:00, 12:00, 19:00) for 4 days with
temperature, daily min/max, wind, gusts and a sky pictogram. MET Norway gives
hourly temperature, humidity, wind and rain amount. Rules
(docs/DATA_SOURCES.md):

1. Temperature and wind: INM is the reference. At each INM slot the MET
   value is compared with INM's; the difference (bias) is interpolated
   linearly between slots and added to MET's hourly values, so the hourly
   shape comes from MET and the level from INM. Outside INM's window the
   correction fades to zero over `FADE_HOURS`.
2. Each day's hourly temperatures are kept inside INM's official tmin/tmax
   (with a 0.5 °C margin).
3. Gusts: only INM has them; they are interpolated between slots.
4. Rain: INM's pictogram gives an official rain level per slot, applied to
   the hours that slot represents. The engine lets the official level raise
   the umbrella decision, and records a disagreement when MET and INM differ.
5. Nothing is blended beyond INM's last slot + FADE_HOURS: those hours stay
   MET-only and the day's confidence says so.
"""
from __future__ import annotations

import math
from bisect import bisect_left
from datetime import timedelta
from typing import Optional

from .models import Hour
from .sources.inm import SLOT_PERIOD, InmPlace, InmSlot

FADE_HOURS = 6
MAX_MATCH_KM = 15.0
TMINMAX_MARGIN = 0.5


def haversine_km(lat1, lon1, lat2, lon2) -> float:
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = p2 - p1, math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def nearest_place(lat: float, lon: float, places: dict[str, InmPlace]) -> tuple[Optional[InmPlace], Optional[float]]:
    best, best_d = None, None
    for p in places.values():
        d = haversine_km(lat, lon, p.lat, p.lon)
        if best_d is None or d < best_d:
            best, best_d = p, d
    if best is None or best_d is None or best_d > MAX_MATCH_KM:
        return None, best_d
    return best, best_d


def _bias_series(hours: list[Hour], slots: list[InmSlot], attr_h: str, attr_s: str):
    """[(time, bias)] at slot times where both values exist."""
    by_time = {h.time: h for h in hours}
    pts = []
    for s in slots:
        h = by_time.get(s.time)
        vs, vh = getattr(s, attr_s), getattr(h, attr_h) if h else None
        if vs is not None and vh is not None:
            pts.append((s.time, vs - vh))
    return pts


def _interp(points, t, fade_hours=FADE_HOURS) -> Optional[float]:
    """Piecewise-linear value at t; fades to 0 outside the points."""
    if not points:
        return None
    times = [p[0] for p in points]
    i = bisect_left(times, t)
    if i < len(times) and times[i] == t:
        return points[i][1]
    if i == 0:
        dt = (times[0] - t) / timedelta(hours=1)
        return None if dt > fade_hours else points[0][1] * (1 - dt / fade_hours)
    if i == len(times):
        dt = (t - times[-1]) / timedelta(hours=1)
        return None if dt > fade_hours else points[-1][1] * (1 - dt / fade_hours)
    (t0, v0), (t1, v1) = points[i - 1], points[i]
    f = (t - t0) / (t1 - t0)
    return v0 + (v1 - v0) * f


def _interp_values(points, t) -> Optional[float]:
    """Linear interpolation without fade (for gusts: no MET value to fall back to)."""
    if not points:
        return None
    times = [p[0] for p in points]
    if t < times[0] - timedelta(hours=3) or t > times[-1] + timedelta(hours=5):
        return None
    i = bisect_left(times, t)
    if i == 0:
        return points[0][1]
    if i == len(times):
        return points[-1][1]
    (t0, v0), (t1, v1) = points[i - 1], points[i]
    return v0 + (v1 - v0) * ((t - t0) / (t1 - t0))


def blend(hours: list[Hour], slots: list[InmSlot]) -> list[Hour]:
    """Return a new list of hours with INM applied. `hours` must be hourly and local."""
    if not slots:
        return hours
    hours = sorted(hours, key=lambda h: h.time)
    t_bias = _bias_series(hours, slots, "temperature", "temperature")
    w_bias = _bias_series(hours, slots, "wind", "wind")
    gusts = [(s.time, s.gust) for s in slots if s.gust is not None]
    day_limits: dict = {}
    for s in slots:
        if s.tmin is not None and s.tmax is not None:
            day_limits[s.time.date()] = (s.tmin, s.tmax)

    # rain windows
    # Each slot covers its INM period; a day with only slot 17 is covered whole.
    per_day: dict = {}
    for s in slots:
        per_day.setdefault(s.time.date(), []).append(s)
    windows = []
    for s in slots:
        lo, hi = SLOT_PERIOD.get(s.slot, (0, 24))
        if len(per_day[s.time.date()]) == 1:
            lo, hi = 0, 24
        midnight = s.time.replace(hour=0)
        windows.append((midnight + timedelta(hours=lo), midnight + timedelta(hours=hi), s))

    out = []
    for h in hours:
        n = Hour(**{**h.__dict__, "sources": list(h.sources), "disagreements": list(h.disagreements)})
        touched = False
        tb = _interp(t_bias, n.time)
        if tb is not None and n.temperature is not None:
            n.temperature = n.temperature + tb
            touched = True
        lim = day_limits.get(n.time.date())
        if lim and n.temperature is not None:
            n.temperature = min(max(n.temperature, lim[0] - TMINMAX_MARGIN), lim[1] + TMINMAX_MARGIN)
            touched = True
        wb = _interp(w_bias, n.time)
        if wb is not None and n.wind is not None:
            n.wind = max(0.0, n.wind + wb)
            touched = True
        g = _interp_values(gusts, n.time)
        if g is not None and n.gust is None:
            n.gust = max(g, n.wind or 0.0)
            touched = True
        for lo, hi, s in windows:
            if lo <= n.time < hi:
                n.official_rain_level = s.rain_level
                n.official_condition = s.condition
                touched = True
                break
        if touched and "inm" not in n.sources:
            n.sources.insert(0, "inm")
        out.append(n)

    # per-window rain agreement: MET wet somewhere in window vs INM level
    by_window: dict[int, list[Hour]] = {}
    for idx, (lo, hi, s) in enumerate(windows):
        by_window[idx] = [h for h in out if lo <= h.time < hi]
    for idx, (lo, hi, s) in enumerate(windows):
        hs = by_window[idx]
        amounts = [h.precipitation for h in hs if h.precipitation is not None]
        if not amounts:
            continue
        met_wet = sum(amounts) >= 0.5
        if (s.rain_level >= 1) != met_wet:
            for h in hs:
                if "precipitation" not in h.disagreements:
                    h.disagreements.append("precipitation")
    return out
