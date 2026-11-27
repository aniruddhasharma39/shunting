import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/app_drawer.dart';
import '../services/api_service.dart';

class LiveTelemetryScreen extends StatefulWidget {
  final String? deviceId;
  final String? deviceCode;
  final String? initialTopic;

  const LiveTelemetryScreen({
    super.key,
    this.deviceId,
    this.deviceCode,
    this.initialTopic,
  });

  @override
  State<LiveTelemetryScreen> createState() => _LiveTelemetryScreenState();
}

class _LiveTelemetryScreenState extends State<LiveTelemetryScreen> {
  bool _isLoading = true;
  bool _autoRefresh = true;
  Timer? _timer;

  List<dynamic> _telemetryLogs = [];
  String _targetDeviceId = 'TX-01';
  String _activeTopicSubscription = 'devices/TX-01/telemetry';

  @override
  void initState() {
    super.initState();
    if (widget.deviceId != null && widget.deviceId!.isNotEmpty) {
      _targetDeviceId = widget.deviceId!;
    } else if (widget.deviceCode != null && widget.deviceCode!.isNotEmpty) {
      _targetDeviceId = widget.deviceCode!;
    }

    if (widget.initialTopic != null && widget.initialTopic!.isNotEmpty) {
      _activeTopicSubscription = widget.initialTopic!;
    } else {
      _activeTopicSubscription = 'devices/$_targetDeviceId/telemetry';
    }

    _fetchLiveTelemetry();
    _startSubscriptionTimer();
  }

  @override
  void dispose() {
    _stopSubscriptionTimer();
    super.dispose();
  }

  void _startSubscriptionTimer() {
    _timer?.cancel();
    if (_autoRefresh) {
      _timer = Timer.periodic(const Duration(seconds: 2), (_) {
        if (mounted) {
          _fetchLiveTelemetry(silent: true);
        }
      });
    }
  }

  void _stopSubscriptionTimer() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _fetchLiveTelemetry({bool silent = false}) async {
    if (!silent && _telemetryLogs.isEmpty) {
      setState(() => _isLoading = true);
    }

    final result = await ApiService.fetchLiveTelemetry(
      deviceId: _targetDeviceId,
      topic: _activeTopicSubscription,
      limit: 60,
    );

    if (mounted) {
      if (result['success']) {
        setState(() {
          _telemetryLogs = result['data'] ?? [];
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
        if (!silent) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result['message'] ?? 'Failed to load telemetry readings'),
              backgroundColor: Colors.redAccent,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  String _formatToIST(dynamic timestamp) {
    if (timestamp == null || timestamp.toString().trim().isEmpty) {
      return '--';
    }
    try {
      final dt = DateTime.parse(timestamp.toString());
      final ist = dt.toUtc().add(const Duration(hours: 5, minutes: 30));

      final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final day = ist.day.toString().padLeft(2, '0');
      final month = months[ist.month - 1];
      final year = ist.year;

      int hour = ist.hour;
      final ampm = hour >= 12 ? 'PM' : 'AM';
      hour = hour % 12;
      if (hour == 0) hour = 12;
      final hourStr = hour.toString().padLeft(2, '0');
      final minuteStr = ist.minute.toString().padLeft(2, '0');
      final secondStr = ist.second.toString().padLeft(2, '0');

      final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
      final diff = nowIst.difference(ist);
      String relTime;
      if (diff.inSeconds <= 0) {
        relTime = 'just now';
      } else if (diff.inSeconds < 30) {
        relTime = '${diff.inSeconds}s ago';
      } else if (diff.inSeconds < 60) {
        relTime = '${diff.inSeconds}s ago';
      } else if (diff.inMinutes < 60) {
        relTime = '${diff.inMinutes}m ago';
      } else if (diff.inHours < 24) {
        relTime = '${diff.inHours}h ago';
      } else {
        relTime = '${diff.inDays}d ago';
      }

      return '$day $month $year, $hourStr:$minuteStr:$secondStr $ampm ($relTime)';
    } catch (_) {
      return timestamp.toString();
    }
  }

  String _formatShortTime(dynamic timestamp) {
    if (timestamp == null || timestamp.toString().trim().isEmpty) return '--';
    try {
      final dt = DateTime.parse(timestamp.toString());
      final ist = dt.toUtc().add(const Duration(hours: 5, minutes: 30));
      int hour = ist.hour;
      final ampm = hour >= 12 ? 'PM' : 'AM';
      hour = hour % 12;
      if (hour == 0) hour = 12;
      final hourStr = hour.toString().padLeft(2, '0');
      final minuteStr = ist.minute.toString().padLeft(2, '0');
      final secondStr = ist.second.toString().padLeft(2, '0');
      return '$hourStr:$minuteStr:$secondStr $ampm';
    } catch (_) {
      return timestamp.toString();
    }
  }

  Map<String, dynamic> _extractReadingFields(dynamic log) {
    if (log is! Map) return {};
    dynamic rawPayload = log['payload'];
    Map<String, dynamic> payloadMap = {};
    if (rawPayload is Map) {
      payloadMap = Map<String, dynamic>.from(rawPayload);
    } else if (rawPayload != null) {
      try {
        final parsed = jsonDecode(rawPayload.toString());
        if (parsed is Map) payloadMap = Map<String, dynamic>.from(parsed);
      } catch (_) {}
    }

    final diag = payloadMap['diagnostics'] is Map ? payloadMap['diagnostics'] : {};
    final readings = payloadMap['readings'] is Map ? payloadMap['readings'] : {};

    final battery = diag['battery_pct'] ?? payloadMap['battery_pct'] ?? log['battery_level'];
    final distanceCm = readings['distance_cm'] ?? payloadMap['distance_cm'] ?? log['distance_cm'];
    final speedKmh = readings['speed_kmh'] ?? payloadMap['speed_kmh'] ?? payloadMap['speed'] ?? log['speed_kmh'];

    double? distM;
    if (distanceCm != null) {
      if (distanceCm is num) {
        distM = distanceCm / 100.0;
      } else {
        final parsed = double.tryParse(distanceCm.toString());
        if (parsed != null) distM = parsed / 100.0;
      }
    }

    double speedVal = 0.0;
    if (speedKmh != null) {
      if (speedKmh is num) {
        speedVal = speedKmh.toDouble();
      } else {
        speedVal = double.tryParse(speedKmh.toString()) ?? 0.0;
      }
    }

    return {
      'distanceM': distM,
      'speedKmh': speedVal,
      'battery': battery,
      'recordedAt': log['recorded_at'],
    };
  }

  @override
  Widget build(BuildContext context) {
    final latestReading = _telemetryLogs.isNotEmpty ? _extractReadingFields(_telemetryLogs[0]) : null;
    final bool hasSignal = _telemetryLogs.isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _targetDeviceId,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const Text(
              'Live Distance & Speed Telemetry',
              style: TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.w500),
            ),
          ],
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
            ),
          ),
        ),
        elevation: 3,
        actions: [
          // Signal status pill
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: hasSignal
                    ? const Color(0xFF10B981).withValues(alpha: 0.15)
                    : const Color(0xFFEF4444).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: hasSignal ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hasSignal ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    hasSignal ? 'Signal Active' : 'No Signal',
                    style: TextStyle(
                      color: hasSignal ? const Color(0xFF34D399) : const Color(0xFFF87171),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: _isLoading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh, color: Colors.white, size: 20),
            tooltip: 'Refresh Telemetry',
            onPressed: () => _fetchLiveTelemetry(),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _fetchLiveTelemetry(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. Hero Digital Distance Card
            _buildHeroReadingCard(latestReading),
            const SizedBox(height: 16),

            // 2. Secondary Metrics Card (Speed, Battery, Timestamp)
            _buildSecondaryMetricsCard(latestReading),
            const SizedBox(height: 20),

            // 3. Operational Log Table Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'RECENT TELEMETRY READINGS',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                    color: Color(0xFF94A3B8),
                  ),
                ),
                Text(
                  '${_telemetryLogs.length} Recorded',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 4. Log Readings List
            if (_isLoading && _telemetryLogs.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_telemetryLogs.isEmpty)
              _buildEmptyState()
            else
              ...List.generate(_telemetryLogs.length, (idx) {
                final reading = _extractReadingFields(_telemetryLogs[idx]);
                return _buildReadingRowItem(reading, idx == 0);
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroReadingCard(Map<String, dynamic>? reading) {
    final distM = reading?['distanceM'] as double?;

    Color bannerColor;
    Color valueColor;
    String statusTitle;
    IconData statusIcon;

    if (distM == null) {
      bannerColor = const Color(0xFF334155);
      valueColor = Colors.white54;
      statusTitle = 'AWAITING ACTIVE SENSOR READING';
      statusIcon = Icons.sensors;
    } else if (distM < 5.0) {
      bannerColor = const Color(0xFFEF4444);
      valueColor = const Color(0xFFF87171);
      statusTitle = 'CRITICAL HAZARD (< 5.0m) — STOP SHUNTING';
      statusIcon = Icons.warning_rounded;
    } else if (distM <= 20.0) {
      bannerColor = const Color(0xFFF59E0B);
      valueColor = const Color(0xFFFBBF24);
      statusTitle = 'APPROACHING TARGET (5.0m - 20.0m) — REDUCE SPEED';
      statusIcon = Icons.speed_rounded;
    } else {
      bannerColor = const Color(0xFF10B981);
      valueColor = const Color(0xFF34D399);
      statusTitle = 'SAFE CLEARANCE (> 20.0m)';
      statusIcon = Icons.verified_user_rounded;
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: bannerColor.withValues(alpha: 0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: bannerColor.withValues(alpha: 0.15),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Status Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
            decoration: BoxDecoration(
              color: bannerColor.withValues(alpha: 0.2),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(statusIcon, color: bannerColor, size: 16),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    statusTitle,
                    style: TextStyle(
                      color: bannerColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),

          // Main Distance Metric Display
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            child: Column(
              children: [
                const Text(
                  'REMAINING CLEARANCE DISTANCE',
                  style: TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      distM != null ? distM.toStringAsFixed(2) : '--',
                      style: TextStyle(
                        color: valueColor,
                        fontSize: 52,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'meters',
                      style: TextStyle(
                        color: valueColor.withValues(alpha: 0.7),
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (distM != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '(${distM.toStringAsFixed(1)} m = ${(distM * 100).toStringAsFixed(0)} cm to Dead End)',
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecondaryMetricsCard(Map<String, dynamic>? reading) {
    final speed = reading?['speedKmh'] as double? ?? 0.0;
    final battery = reading?['battery'];
    final timeStr = _formatToIST(reading?['recordedAt']);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Speed
              Expanded(
                child: _buildMetricTile(
                  icon: Icons.speed,
                  iconColor: const Color(0xFF38BDF8),
                  label: 'CURRENT SPEED',
                  value: '${speed.toStringAsFixed(1)} km/h',
                  valueColor: Colors.white,
                ),
              ),
              Container(width: 1, height: 40, color: const Color(0xFF334155)),
              // Battery
              Expanded(
                child: _buildMetricTile(
                  icon: Icons.battery_charging_full_rounded,
                  iconColor: const Color(0xFF10B981),
                  label: 'BATTERY LEVEL',
                  value: battery != null ? '$battery%' : '--',
                  valueColor: Colors.white,
                ),
              ),
            ],
          ),
          const Divider(color: Color(0xFF334155), height: 20),
          Row(
            children: [
              const Icon(Icons.access_time_rounded, size: 14, color: Color(0xFF94A3B8)),
              const SizedBox(width: 8),
              const Text(
                'Last Telemetry Update: ',
                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
              ),
              Expanded(
                child: Text(
                  timeStr,
                  style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(color: valueColor, fontSize: 18, fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }

  Widget _buildReadingRowItem(Map<String, dynamic> reading, bool isLatest) {
    final distM = reading['distanceM'] as double?;
    final speed = reading['speedKmh'] as double? ?? 0.0;
    final timeStr = _formatShortTime(reading['recordedAt']);

    Color statusColor;
    String statusText;
    if (distM == null) {
      statusColor = Colors.grey;
      statusText = 'Awaiting';
    } else if (distM < 5.0) {
      statusColor = const Color(0xFFEF4444);
      statusText = 'Critical';
    } else if (distM <= 20.0) {
      statusColor = const Color(0xFFF59E0B);
      statusText = 'Approaching';
    } else {
      statusColor = const Color(0xFF10B981);
      statusText = 'Safe';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isLatest ? const Color(0xFF38BDF8).withValues(alpha: 0.5) : const Color(0xFF334155),
          width: isLatest ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: [
          // Timestamp
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                timeStr,
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
              ),
              if (isLatest)
                const Text(
                  'LATEST',
                  style: TextStyle(color: Color(0xFF38BDF8), fontSize: 9, fontWeight: FontWeight.bold),
                ),
            ],
          ),
          const Spacer(),
          // Distance
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                distM != null ? '${distM.toStringAsFixed(2)} m' : '-- m',
                style: TextStyle(
                  color: distM != null ? statusColor : Colors.white60,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                '${speed.toStringAsFixed(1)} km/h',
                style: const TextStyle(color: Colors.white38, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(width: 14),
          // Status Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: statusColor.withValues(alpha: 0.4)),
            ),
            child: Text(
              statusText,
              style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF0284C7).withValues(alpha: 0.15),
            ),
            child: const Icon(Icons.radar, size: 36, color: Color(0xFF38BDF8)),
          ),
          const SizedBox(height: 14),
          Text(
            'Waiting for Signal from $_targetDeviceId',
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          const Text(
            'Readings will update automatically as soon as the physical device transmits active distance and speed telemetry.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
