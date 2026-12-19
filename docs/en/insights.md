# Usage insights & recommendations

## Usage stats

- **Stats** over 7 / 30 / 90 days: most used, **neglected** (used before, then stopped) and
  never-launched apps.
- Real system foreground time and per-app traffic (with usage access) sit next to 囤囤's own
  launch history.

## Recommendations

Recommendations suggest up to **8 apps** for the current time of day, learned from timestamped
launches recorded when you launch apps from 囤囤 (home-screen widget taps count too).

### How it scores

- **Smooth time-of-day model, not fixed buckets.** Each launch contributes a Gaussian kernel
  (σ = 45 minutes) over the day, so a habit split across a bucket boundary is not halved.
- **Recency.** Older launches lose weight with a 30-day half-life, so routines can drift.
- **Workday / weekend models.** Workdays (Mon–Fri) share one model and weekends share another.
  Launches of the other day type are down-weighted (0.35×) but remain available, so a gap on one
  day type can borrow the other's routine.
- **Standout weekdays.** Inside the shared model, if today's weekday accounts for a much larger
  share of the current-slot signal than its expected share (at least 1.8× the expected 1/5 on a
  workday or 1/2 on a weekend), the app is marked **day-focused** and featured first on that
  weekday and time slot. On other weekdays it follows the normal shared ranking.
- **Diversified ranking.** Candidates are ranked by `sqrt(score) × prominence` (prominence is the
  current-slot score divided by the app's daily mean, clamped to 1–3), so a clear time-of-day habit
  can outrank an app that is used heavily but evenly all day.

### Filling the slots

The list is filled to 8 in priority order so it does not stay half empty:

1. Strong current-slot habits (prominent now), with day-focused apps first.
2. Weaker apps still present in the current slot (for example apps used all day).
3. Habits from other time slots, preferring slots nearest to now.
4. Apps with only sparse history (single launches), as a last resort.

### Stability

- The in-app **Recommendations** grid and the **[home-screen widget](launcher.md#recommended-apps)**
  use the same results.
- The order is fixed for the current hour: launching an app updates its count and time but does
  not reshuffle the other icons; it picks up a new layout at the next hour (or when refreshed from
  the widget settings).
- Recommendations can be turned off in Settings; with no suggestions yet, the widget falls back to
  most-used / pinned apps.
