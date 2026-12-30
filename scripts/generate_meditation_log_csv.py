#!/usr/bin/env python3
"""Generate a realistic 3-year ekaTimer meditation log CSV for screenshots.

Outputs columns matching CsvDataService.parseCsvString():
  startTime,endTime,durationSeconds,targetDurationSeconds,timerMode,completed,notes,intention,rating

Usage:
  python3 scripts/generate_meditation_log_csv.py
  python3 scripts/generate_meditation_log_csv.py --years 3 --output scripts/test_meditation_log_3years.csv
"""

from __future__ import annotations

import argparse
import csv
from datetime import date, datetime, time, timedelta
from pathlib import Path
import random


HEADERS = [
    "startTime",
    "endTime",
    "durationSeconds",
    "targetDurationSeconds",
    "timerMode",
    "completed",
    "notes",
    "intention",
    "rating",
]

INTENTIONS = [
    "Breath awareness",
    "Morning Anapanasati",
    "Metta & clarity",
    "Body scan",
    "Evening stillness",
    "Quiet awareness",
    "Walking & sitting",
    "Letting go",
]

NOTES_POOL = [
    "Steady breath, calm mind.",
    "Mind wandered early, settled in the second half.",
    "Deep stillness after 20 minutes.",
    "Light posture adjustment mid-sit, peaceful finish.",
    "Clear awareness of sensations and sound.",
    "Gentle loving-kindness practice before rest.",
    "Strong focus throughout the session.",
    "Noticeable calm carried into the day.",
]


SESSION_SLOTS = [
    (5, 0, 30),   # Early morning: 05:00-05:30
    (9, 30, 45),  # Mid-morning:   09:30-10:15
    (14, 30, 45), # Afternoon:     14:30-15:15
    (19, 30, 45), # Evening:       19:30-20:15
]


def _pick_session_plan(
    day: date,
    rng: random.Random,
    *,
    is_retreat_window: bool,
) -> list[tuple[time, int, int, str, int]]:
    """Return 3-4 non-overlapping sessions averaging ~1.5h (5400s) each."""
    sessions: list[tuple[time, int, int, str, int]] = []
    count = 4 if is_retreat_window else rng.choice([3, 4])
    selected_slots = sorted(rng.sample(SESSION_SLOTS, count))

    duration_pool = [3600, 4500, 5400, 6300, 7200]
    duration_weights = [10, 20, 40, 20, 10]

    for hour, min_low, max_offset in selected_slots:
        offset_mins = min_low + rng.randint(0, max_offset)
        start_hour = hour + offset_mins // 60
        start_min = offset_mins % 60
        start_clock = time(start_hour, start_min, rng.randint(0, 59))

        if is_retreat_window:
            dur = rng.choices([4500, 5400, 6300, 7200], weights=[20, 45, 25, 10], k=1)[0]
            sessions.append((start_clock, dur, dur, "timed", 1))
            continue

        mode = rng.choices(["timed", "endAt", "unlimited"], weights=[72, 18, 10], k=1)[0]
        completed = 0 if rng.random() < 0.05 else 1

        if mode == "unlimited":
            target_s = 0
            duration_s = rng.choice([4500, 5100, 5400, 6000, 6300])
            completed = 1
        elif completed == 0:
            target_s = 7200
            duration_s = rng.choice([4500, 4800, 5400])
        else:
            target_s = rng.choices(duration_pool, weights=duration_weights, k=1)[0]
            duration_s = target_s

        sessions.append((start_clock, duration_s, target_s, mode, completed))

    return sessions


def generate_sessions(
    end_date: date,
    years: int,
    seed: int,
) -> list[list[str]]:
    """Generate 3 calendar years of realistic meditation rows up to end_date."""
    rng = random.Random(seed)
    start_year = end_date.year - (years - 1)
    start_date = date(start_year, 1, 1)

    # Guarantee an impressive active streak right through today (e.g. 21 days)
    active_streak_days = 21
    active_streak_start = end_date - timedelta(days=active_streak_days - 1)

    # Include one 34-day retreat/habit streak earlier in the middle year so Best Streak > Current Streak
    mid_year = min(start_year + 1, end_date.year)
    best_streak_start = date(mid_year, 3, 1)
    best_streak_end = best_streak_start + timedelta(days=33)

    rows: list[list[str]] = []
    now_dt = datetime.now()

    cur = start_date
    total_days = (end_date - start_date).days + 1
    for _ in range(total_days):
        progress_ratio = (cur - start_date).days / max(total_days - 1, 1)
        # Practice consistency improves gently over the 3 years (62% -> 84%)
        base_probability = 0.62 + 0.22 * progress_ratio

        in_forced_streak = (
            cur >= active_streak_start
            or (best_streak_start <= cur <= best_streak_end)
        )
        # Leave a natural break day right before the active streak so streak counts cleanly
        is_pre_streak_break = cur == (active_streak_start - timedelta(days=1))

        if not is_pre_streak_break and (in_forced_streak or rng.random() < base_probability):
            is_retreat = (best_streak_start + timedelta(days=10)) <= cur <= (
                best_streak_start + timedelta(days=16)
            )
            planned = _pick_session_plan(cur, rng, is_retreat_window=is_retreat)

            for clock, duration_s, target_s, mode, completed in planned:
                start_dt = datetime.combine(cur, clock)
                end_dt = start_dt + timedelta(seconds=duration_s)

                # Never emit future timestamps if running earlier on end_date
                if cur == end_date and end_dt > now_dt:
                    shifted_start = now_dt - timedelta(seconds=duration_s + 300)
                    if shifted_start.date() != cur:
                        seconds_since_midnight = int(
                            (now_dt - datetime.combine(cur, time.min)).total_seconds()
                        )
                        if seconds_since_midnight < 180:
                            continue
                        duration_s = min(duration_s, max(120, seconds_since_midnight - 120))
                        if target_s > 0:
                            target_s = duration_s
                        shifted_start = now_dt - timedelta(seconds=duration_s + 60)
                    start_dt = shifted_start
                    end_dt = start_dt + timedelta(seconds=duration_s)

                intention = rng.choice(INTENTIONS) if rng.random() < 0.72 else ""
                note = rng.choice(NOTES_POOL) if rng.random() < 0.35 else ""
                rating = (
                    str(rng.choices([3, 4, 5], weights=[15, 42, 43], k=1)[0])
                    if rng.random() < 0.78
                    else ""
                )

                rows.append([
                    start_dt.isoformat(timespec="milliseconds"),
                    end_dt.isoformat(timespec="milliseconds"),
                    str(duration_s),
                    str(target_s),
                    mode,
                    str(completed),
                    note,
                    intention,
                    rating,
                ])

        cur += timedelta(days=1)

    # Sort newest-first just like app exports
    rows.sort(key=lambda r: r[0], reverse=True)
    return rows


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generate a 3-year meditation log CSV compatible with ekaTimer import.",
    )
    parser.add_argument(
        "--years",
        type=int,
        default=3,
        help="Number of calendar years to generate ending at --end-date (default: 3).",
    )
    parser.add_argument(
        "--end-date",
        type=date.fromisoformat,
        default=date.today(),
        help="Inclusive end date in YYYY-MM-DD (default: today).",
    )
    parser.add_argument(
        "--seed",
        type=int,
        default=42,
        help="Random seed for reproducible output (default: 42).",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("scripts/test_meditation_log_3years.csv"),
        help="Output CSV path (default: scripts/test_meditation_log_3years.csv).",
    )
    args = parser.parse_args()

    rows = generate_sessions(
        end_date=args.end_date,
        years=max(1, args.years),
        seed=args.seed,
    )

    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f, lineterminator="\n")
        writer.writerow(HEADERS)
        writer.writerows(rows)

    total_seconds = sum(int(r[2]) for r in rows)
    total_hours = total_seconds / 3600
    avg_session_hours = (total_seconds / len(rows) / 3600) if rows else 0.0
    active_days = len({r[0][:10] for r in rows})
    avg_sessions_per_day = (len(rows) / active_days) if active_days else 0.0
    print(
        f"Generated {len(rows)} sessions across {active_days} active days "
        f"spanning {args.years} years ({total_hours:.1f}h total, "
        f"avg {avg_session_hours:.2f}h/session, "
        f"{avg_sessions_per_day:.2f} sessions/day) -> {args.output}"
    )


if __name__ == "__main__":
    main()
