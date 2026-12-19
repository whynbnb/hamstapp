import 'dart:math' as math;

import '../models/launch_event.dart';

/// A time-of-day based suggestion produced by [Recommender].
class Recommendation {
  final String packageName;

  /// Habit strength right now. Higher means the app is used more consistently
  /// around this time of day.
  final double score;

  /// Representative minute of day (0..1439) the app is usually launched at.
  final int typicalMinute;

  /// How many distinct days contributed to this suggestion.
  final int sampleDays;

  /// True when today's weekday is a standout for this app at this time slot
  /// (compared with the shared workday/weekend routine), so it should be
  /// featured today.
  final bool dayFocus;

  const Recommendation({
    required this.packageName,
    required this.score,
    required this.typicalMinute,
    required this.sampleDays,
    this.dayFocus = false,
  });
}

/// Learns "what do I usually open around this time" from timestamped launches.
///
/// Strategy (deliberately not fixed time buckets):
///
/// * Each launch contributes a smooth kernel over the time of day, centered on
///   the moment it happened. A launch at 07:55 and one at 08:05 both weigh on a
///   query at 08:00, so a habit split across a bucket boundary is not halved.
/// * Recent launches weigh more than old ones (exponential half-life), so
///   routines can drift.
/// * Workdays (Mon–Fri) share one model and weekends share another. Other-day
///   type launches are down-weighted but still available as filler, so a
///   workday gap can fall back to weekend routines and vice versa.
/// * A specific weekday can stand out inside its shared model (e.g. a Monday
///   morning meeting app). Those day-focused apps are featured first on that
///   weekday and time slot.
/// * The list is filled to [limit]: strong current-slot habits first, then
///   weaker current-slot candidates, then apps whose habit is in another time
///   slot (nearest slots first), and finally apps with only sparse history so
///   the section stays useful instead of staying half empty.
class Recommender {
  const Recommender._();

  static const int minutesPerDay = 1440;

  /// Width of the time-of-day kernel, in minutes.
  static const double sigmaMinutes = 45;

  /// Launches older than this many days lose half their weight.
  static const double halfLifeDays = 30;

  /// Ignore launches further than this many sigmas from the query time.
  static const double maxSigmas = 3;

  /// Minimum number of recorded launches before an app can be suggested as a
  /// regular (strong or fallback) candidate. Sparse apps only fill leftovers.
  static const int minEvents = 2;

  /// Minimum distinct days with a launch near the query time. One is enough so
  /// a routine can show up the same day it is first observed.
  static const int minDays = 1;

  /// "Now" must be at least this much stronger than the app's daily average.
  static const double minProminence = 1.3;

  /// How strongly a launch whose weekday/weekend type differs from "now" is
  /// down-weighted. Kept non-zero so a gap can still borrow from the other
  /// day type.
  static const double otherDayTypeWeight = 0.35;

  /// Width used to prefer nearby time-of-day habits when filling gaps.
  static const double fillSigmaMinutes = 180;

  /// A weekday must carry at least this multiple of its expected share of the
  /// app's shared-model launches to be treated as a standout for that day.
  static const double dayFocusShareFactor = 1.8;

  /// Suggests up to [limit] apps for the moment [nowMillis].
  static List<Recommendation> recommend(
    List<LaunchEvent> events, {
    required int nowMillis,
    int limit = 8,
    double sigma = sigmaMinutes,
    double halfLife = halfLifeDays,
    int minEvents = minEvents,
    int minDays = minDays,
    double minProminence = minProminence,
  }) {
    if (limit <= 0) return const <Recommendation>[];
    final now = DateTime.fromMillisecondsSinceEpoch(nowMillis);
    final nowTod = now.hour * 60 + now.minute;
    final nowIsWorkday = _isWorkday(now);
    final expectedDayShare = nowIsWorkday ? 1 / 5 : 1 / 2;

    final grouped = <String, List<_Sample>>{};
    for (final e in events) {
      if (e.at <= 0 || e.at > nowMillis) continue;
      final ageDays = (nowMillis - e.at) / Duration.millisecondsPerDay;
      final at = DateTime.fromMillisecondsSinceEpoch(e.at);
      final atWorkday = _isWorkday(at);
      grouped.putIfAbsent(e.packageName, () => <_Sample>[]).add(
            _Sample(
              tod: at.hour * 60 + at.minute,
              // Weight is folded in once for this query's day type.
              weight: math.pow(0.5, ageDays / halfLife).toDouble() *
                  (atWorkday == nowIsWorkday ? 1.0 : otherDayTypeWeight),
              weekday: at.weekday,
              dayKey: '${at.year}-${at.month}-${at.day}',
            ),
          );
    }

    final focused = <Recommendation>[];
    final currentWeak = <Recommendation>[];
    final otherSlots = <Recommendation>[];
    final sparse = <Recommendation>[];

    for (final entry in grouped.entries) {
      final samples = entry.value;
      if (samples.isEmpty) continue;
      final isSparse = samples.length < minEvents;

      // Score at "now" plus the near-now metadata (days, typical minute and
      // how much of the shared signal belongs to today's weekday).
      var scoreNow = 0.0;
      final days = <String>{};
      final sameWeekdayDays = <String>{};
      var sameWeekdayScore = 0.0;
      var sinSum = 0.0;
      var cosSum = 0.0;
      for (final s in samples) {
        final d = _circularDistance(nowTod, s.tod);
        if (d > sigma * maxSigmas) continue;
        final k = math.exp(-0.5 * (d / sigma) * (d / sigma));
        final w = s.weight * k;
        scoreNow += w;
        days.add(s.dayKey);
        if (s.weekday == now.weekday) {
          sameWeekdayScore += w;
          sameWeekdayDays.add(s.dayKey);
        }
        final rad = 2 * math.pi * s.tod / minutesPerDay;
        sinSum += w * math.sin(rad);
        cosSum += w * math.cos(rad);
      }
      final typical = scoreNow > 0
          ? _circularMeanMinute(sinSum, cosSum)
          : _peakMinute(samples, sigma);

      // Whole-day profile: daily mean for prominence and the strongest slot
      // for filling gaps with other times of day.
      var daySum = 0.0;
      var peakScore = 0.0;
      var peakMinute = 0;
      const samplesPerDay = 48;
      for (var i = 0; i < samplesPerDay; i++) {
        final minute = i * (minutesPerDay ~/ samplesPerDay);
        final value = _scoreAt(minute, samples, sigma);
        daySum += value;
        if (value > peakScore) {
          peakScore = value;
          peakMinute = minute;
        }
      }
      final dayMean = daySum / samplesPerDay;
      final prominence = dayMean > 0 ? scoreNow / dayMean : 0.0;
      final allDays = <String>{for (final s in samples) s.dayKey}.length;

      if (isSparse) {
        final proximity = _proximity(nowTod, peakMinute);
        sparse.add(
          Recommendation(
            packageName: entry.key,
            score: math.sqrt(peakScore) * (0.30 + 0.70 * proximity),
            typicalMinute: samples.length == 1 ? samples.first.tod : peakMinute,
            sampleDays: allDays,
          ),
        );
        continue;
      }

      final primary = scoreNow > 0 &&
          days.length >= minDays &&
          dayMean > 0 &&
          prominence >= minProminence;
      if (primary) {
        final share = sameWeekdayScore / scoreNow;
        final dayFocus = sameWeekdayDays.isNotEmpty &&
            share >= expectedDayShare * dayFocusShareFactor;
        final focusedProminence = prominence.clamp(1.0, 3.0);
        final rank = math.sqrt(scoreNow) * focusedProminence;
        focused.add(
          Recommendation(
            packageName: entry.key,
            score: rank,
            typicalMinute: typical,
            sampleDays: days.length,
            dayFocus: dayFocus,
          ),
        );
        continue;
      }

      if (scoreNow > 0) {
        // Still in the current slot, just not a prominent peak (e.g. an app
        // used all day). Prefer it before habits from unrelated times.
        currentWeak.add(
          Recommendation(
            packageName: entry.key,
            score: math.sqrt(scoreNow),
            typicalMinute: typical,
            sampleDays: days.length,
          ),
        );
      } else {
        // The app's habit lives in another time slot. Prefer nearby slots and
        // otherwise stronger habits so gaps fill naturally.
        final proximity = _proximity(nowTod, peakMinute);
        otherSlots.add(
          Recommendation(
            packageName: entry.key,
            score: math.sqrt(peakScore) * (0.40 + 0.60 * proximity),
            typicalMinute: peakMinute,
            sampleDays: allDays,
          ),
        );
      }
    }

    int byRank(Recommendation a, Recommendation b) {
      final c = b.score.compareTo(a.score);
      if (c != 0) return c;
      return a.packageName.compareTo(b.packageName);
    }

    focused.sort((a, b) {
      if (a.dayFocus != b.dayFocus) return a.dayFocus ? -1 : 1;
      return byRank(a, b);
    });
    currentWeak.sort(byRank);
    otherSlots.sort(byRank);
    sparse.sort(byRank);

    final out = <Recommendation>[];
    void append(List<Recommendation> list) {
      for (final r in list) {
        if (out.length >= limit) return;
        out.add(r);
      }
    }

    append(focused);
    append(currentWeak);
    append(otherSlots);
    append(sparse);
    return out;
  }

  static double _scoreAt(int minute, List<_Sample> samples, double sigma) {
    var sum = 0.0;
    for (final s in samples) {
      final d = _circularDistance(minute, s.tod);
      if (d > sigma * maxSigmas) continue;
      sum += s.weight * math.exp(-0.5 * (d / sigma) * (d / sigma));
    }
    return sum;
  }

  static int _peakMinute(List<_Sample> samples, double sigma) {
    var bestScore = 0.0;
    var bestMinute = 0;
    const samplesPerDay = 48;
    for (var i = 0; i < samplesPerDay; i++) {
      final minute = i * (minutesPerDay ~/ samplesPerDay);
      final value = _scoreAt(minute, samples, sigma);
      if (value > bestScore) {
        bestScore = value;
        bestMinute = minute;
      }
    }
    return bestMinute;
  }

  static double _proximity(int nowTod, int peakMinute) {
    final dist = _circularDistance(nowTod, peakMinute);
    final ratio = dist / fillSigmaMinutes;
    return math.exp(-0.5 * ratio * ratio);
  }

  static bool _isWorkday(DateTime d) => d.weekday <= DateTime.friday;

  /// Shortest distance between two minutes of day, handling the midnight wrap.
  static double _circularDistance(int a, int b) {
    final raw = (a - b) % minutesPerDay;
    final d = raw < 0 ? raw + minutesPerDay : raw;
    return d <= minutesPerDay / 2 ? d.toDouble() : (minutesPerDay - d).toDouble();
  }

  static int _circularMeanMinute(double sinSum, double cosSum) {
    if (sinSum == 0 && cosSum == 0) return 0;
    var deg = math.atan2(sinSum, cosSum) * 180 / math.pi;
    if (deg < 0) deg += 360;
    return ((deg / 360) * minutesPerDay).round() % minutesPerDay;
  }
}

class _Sample {
  final int tod;
  final double weight;
  final int weekday;
  final String dayKey;

  const _Sample({
    required this.tod,
    required this.weight,
    required this.weekday,
    required this.dayKey,
  });
}
