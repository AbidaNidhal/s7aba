"""Load the TOML rule set into a read-only structure."""
from __future__ import annotations

import tomllib
from dataclasses import dataclass
from pathlib import Path
from typing import Any

DEFAULT_RULES = Path(__file__).with_name("rules.toml")


@dataclass(frozen=True)
class Level:
    index: int
    id: str
    min_feels: float
    clo: float
    top: str
    bottom: str
    outer: str


class Rules:
    def __init__(self, raw: dict[str, Any]):
        self.raw = raw
        self.version: str = raw["rules_version"]
        self.periods: dict[str, tuple[int, int]] = {
            k: (int(v[0]), int(v[1])) for k, v in raw["periods"].items()
        }
        t = raw["thermal"]
        self.thermal = t
        self.levels: list[Level] = [
            Level(i, lv["id"], float(lv["min_feels"]), float(lv["clo"]),
                  lv["top"], lv["bottom"], lv["outer"])
            for i, lv in enumerate(t["levels"])
        ]
        mins = [lv.min_feels for lv in self.levels]
        if mins != sorted(mins, reverse=True):
            raise ValueError("thermal.levels must be ordered warmest first")
        self.rain = raw["rain"]
        self.uv = raw["uv"]
        self.wind = raw["wind"]
        self.heat = raw["heat"]
        self.cold = raw["cold"]
        self.footwear = raw["footwear"]
        self.merge = raw["merge"]
        self.activities = raw["activities"]
        self.fabrics = raw["fabrics"]
        self.compare = raw["compare"]

    def level_for(self, feels: float) -> Level:
        for lv in self.levels:
            if feels >= lv.min_feels:
                return lv
        return self.levels[-1]

    def level_by_id(self, level_id: str) -> Level:
        for lv in self.levels:
            if lv.id == level_id:
                return lv
        raise KeyError(level_id)


def load_rules(path: Path | str | None = None) -> Rules:
    with open(path or DEFAULT_RULES, "rb") as f:
        return Rules(tomllib.load(f))
