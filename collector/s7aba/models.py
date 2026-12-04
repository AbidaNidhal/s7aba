"""Internal, provider-neutral weather records.

These never leave the collector. The published JSON is built from them by
`s7aba.output`, which exposes only what the app needs.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime
from typing import Optional


@dataclass
class Hour:
    time: datetime                      # timezone-aware, local (Africa/Tunis)
    temperature: Optional[float] = None  # °C at 2 m
    humidity: Optional[float] = None     # % relative humidity
    wind: Optional[float] = None         # km/h at 10 m, mean
    gust: Optional[float] = None         # km/h at 10 m
    precipitation: Optional[float] = None       # mm in the hour
    precipitation_probability: Optional[float] = None  # %
    uv: Optional[float] = None           # UV index (all-sky)
    uv_clear_sky: bool = False           # True if `uv` is a clear-sky upper bound
    cloud: Optional[float] = None        # % total cloud cover
    radiation: Optional[float] = None    # W/m2 global horizontal irradiance
    is_day: Optional[bool] = None
    weather_code: Optional[int] = None   # WMO 4677 code
    official_rain_level: Optional[int] = None  # INM: 0 dry, 1 light, 2 moderate, 3 heavy/storm
    official_condition: Optional[str] = None   # INM pictogram mapped to an S7ABA condition id
    coarse: bool = False                 # interpolated from a 6-hourly provider step
    sources: list[str] = field(default_factory=list)
    disagreements: list[str] = field(default_factory=list)

    @property
    def hour(self) -> int:
        return self.time.hour
