import 'package:health/health.dart';

/// Wraps Google Health Connect interactions.
class HealthService {
  HealthService._();
  static final HealthService instance = HealthService._();

  static const List<HealthDataType> _types = [
    HealthDataType.STEPS,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.HEART_RATE,
    HealthDataType.ACTIVE_ENERGY_BURNED,   // Specific active effort
    HealthDataType.TOTAL_CALORIES_BURNED,  // Base BMR + Active (Google Fit writes this)
    HealthDataType.DISTANCE_DELTA,
  ];

  bool _configured = false;

  // ── Availability ──────────────────────────────────────────────────────────
  /// Returns the SDK status. Handles the nullable return in health 13.x.
  Future<HealthConnectSdkStatus> sdkStatus() async {
    _ensureConfigured();
    try {
      // getHealthConnectSdkStatus() returns HealthConnectSdkStatus?
      final status = await Health().getHealthConnectSdkStatus();
      return status ?? HealthConnectSdkStatus.sdkUnavailable;
    } catch (_) {
      return HealthConnectSdkStatus.sdkUnavailable;
    }
  }

  Future<bool> isAvailable() async {
    final s = await sdkStatus();
    return s == HealthConnectSdkStatus.sdkAvailable;
  }

  /// Open Play Store to install / update Health Connect.
  Future<void> promptInstall() async {
    try {
      await Health().installHealthConnect();
    } catch (_) {}
  }

  // ── Permissions ───────────────────────────────────────────────────────────
  Future<bool> requestPermissions() async {
    _ensureConfigured();
    try {
      return await Health().requestAuthorization(
        _types,
        permissions: List.filled(_types.length, HealthDataAccess.READ),
      );
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasPermissions() async {
    _ensureConfigured();
    try {
      final result = await Health().hasPermissions(
        _types,
        permissions: List.filled(_types.length, HealthDataAccess.READ),
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  // ── Data fetching ─────────────────────────────────────────────────────────
  /// Fetches today's health summary. Returns `null` on any error.
  Future<HealthSummary?> fetchTodaySummary() async {
    _ensureConfigured();
    try {
      final now      = DateTime.now();
      final midnight = DateTime(now.year, now.month, now.day);
      final start    = midnight.subtract(const Duration(days: 1));

      // 1. Native aggregate for Steps (resolves watch/phone overlaps perfectly)
      int aggregatedSteps = 0;
      try {
        aggregatedSteps = (await Health().getTotalStepsInInterval(midnight, now)) ?? 0;
      } catch (e) {
        // Fallback or ignore
      }

      // 2. Fetch raw points for everything else
      // getHealthAggregateDataFromTypes throws exceptions on certain devices
      // so we use raw points for Calories, Distance, HR, and Sleep.
      final points = await Health().getHealthDataFromTypes(
        types: [
          HealthDataType.ACTIVE_ENERGY_BURNED,
          HealthDataType.TOTAL_CALORIES_BURNED,
          HealthDataType.DISTANCE_DELTA,
          HealthDataType.HEART_RATE,
          HealthDataType.SLEEP_ASLEEP,
        ],
        startTime: start,
        endTime: now,
      );

      double activeCal = 0;
      double totalCal  = 0;
      double distance  = 0;
      double hrSum     = 0;
      int    hrCount   = 0;
      double sleepMin  = 0;

      // Parse raw points
      final dedupedRaw = Health().removeDuplicates(points);
      
      for (final pt in dedupedRaw) {
        final v = pt.value;
        final isToday = !pt.dateFrom.isBefore(midnight);

        switch (pt.type) {
          case HealthDataType.ACTIVE_ENERGY_BURNED:
            if (isToday) activeCal += _num(v);
          case HealthDataType.TOTAL_CALORIES_BURNED:
            if (isToday) totalCal += _num(v);
          case HealthDataType.DISTANCE_DELTA:
            if (isToday) distance += _num(v);
          case HealthDataType.HEART_RATE:
            if (isToday) {
              hrSum += _num(v);
              hrCount++;
            }
          case HealthDataType.SLEEP_ASLEEP:
            // Sleep spans overnight, so include anything in the last 24h
            sleepMin += pt.dateTo.difference(pt.dateFrom).inMinutes;
          default:
            break;
        }
      }

      // Google Fit's main ring shows Active Energy, not Total Calories (which includes resting BMR).
      // We will prefer Active Energy. If Active Energy is completely 0 but Total is available, fallback.
      double displayCalories = activeCal > 0 ? activeCal : totalCal;

      return HealthSummary(
        steps:          aggregatedSteps,
        caloriesBurned: displayCalories.round(),
        distanceMeters: distance.round(),
        avgHeartRate:   hrCount > 0 ? (hrSum / hrCount).round() : null,
        sleepMinutes:   sleepMin.round(),
      );
    } catch (_) {
      return null;
    }
  }

  void _ensureConfigured() {
    if (!_configured) {
      Health().configure();
      _configured = true;
    }
  }

  double _num(HealthValue v) =>
      v is NumericHealthValue ? v.numericValue.toDouble() : 0;
}

// ── Value object ──────────────────────────────────────────────────────────
class HealthSummary {
  final int  steps;
  final int  caloriesBurned;
  final int  distanceMeters;
  final int? avgHeartRate;
  final int  sleepMinutes;

  const HealthSummary({
    required this.steps,
    required this.caloriesBurned,
    required this.distanceMeters,
    required this.avgHeartRate,
    required this.sleepMinutes,
  });

  String get sleepFormatted {
    final h = sleepMinutes ~/ 60;
    final m = sleepMinutes % 60;
    if (h == 0 && m == 0) return '—';
    if (h == 0) return '${m}m';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  String get distanceFormatted {
    if (distanceMeters == 0) return '—';
    if (distanceMeters < 1000) return '${distanceMeters}m';
    return '${(distanceMeters / 1000).toStringAsFixed(1)}km';
  }
}
