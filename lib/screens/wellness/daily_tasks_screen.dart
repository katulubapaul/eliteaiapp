import 'dart:async';
import 'package:flutter/material.dart';
import 'package:health/health.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/database_service.dart';
import '../../services/health_service.dart';
import '../chat_screen.dart';
import 'crisis_support_screen.dart';

import '../../widgets/common/typing_loader.dart';

class DailyTasksScreen extends StatefulWidget {
  const DailyTasksScreen({super.key});

  @override
  State<DailyTasksScreen> createState() => _DailyTasksScreenState();
}

class _DailyTasksScreenState extends State<DailyTasksScreen> with WidgetsBindingObserver {

  // ── Task definitions ───────────────────────────────────────────────────────
  static const List<Map<String, dynamic>> _taskDefs = [
    {
      'id': 'breathing',
      'icon': Icons.air,
      'title': 'Morning Breathing',
      'subtitle': '4-7-8 technique • 5 min',
      'description':
          'Find a quiet spot. Breathe in slowly for 4 counts, hold for 7 counts, then exhale completely for 8 counts. Repeat 4 times.',
      'tip': 'This technique activates your nervous system\'s calm response.',
    },
    {
      'id': 'hydration',
      'icon': Icons.water_drop_outlined,
      'title': 'Hydration Moment',
      'subtitle': 'Mindful glass of water • 2 min',
      'description':
          'Pour yourself a full glass of water. Drink it slowly, noticing the sensation. Dehydration silently worsens anxiety and low mood.',
      'tip': 'Even mild dehydration can affect your mood significantly.',
    },
    {
      'id': 'gratitude',
      'icon': Icons.favorite_outline,
      'title': 'Gratitude Journal',
      'subtitle': 'Write 3 things • 10 min',
      'description':
          'Write three specific things you are grateful for today — big or small. A warm meal, a kind word, the morning light.',
      'tip': 'Gratitude rewires the brain toward positivity over time.',
    },
    {
      'id': 'walk',
      'icon': Icons.directions_walk_rounded,
      'title': 'Mindful Walk',
      'subtitle': 'Notice your surroundings • 10 min',
      'description':
          'Step outside. Notice 5 things you can see, 4 you can touch, 3 you can hear. This grounds you in the present.',
      'tip': 'Movement is one of the most effective natural mood lifters.',
    },
    {
      'id': 'bodyscan',
      'icon': Icons.self_improvement,
      'title': 'Body Scan',
      'subtitle': 'Sit quietly • 8 min',
      'description':
          'Sit comfortably. Slowly bring attention from your head to your toes. Notice tension without judgment; breathe into those areas.',
      'tip': 'The body holds emotions — scanning helps release them gently.',
    },
    {
      'id': 'chat',
      'icon': Icons.chat_bubble_outline_rounded,
      'title': 'Melinda Check-in',
      'subtitle': 'Share your day • 5 min',
      'description':
          'Open Melinda and share how you are feeling today. Even one honest sentence makes a difference.',
      'tip': 'Speaking your feelings helps process them.',
      'openChat': true,
    },
    {
      'id': 'reflection',
      'icon': Icons.nightlight_round,
      'title': 'Evening Reflection',
      'subtitle': 'One sentence • 3 min',
      'description':
          'Write one sentence about how you felt today. Not how you should feel — how you actually felt.',
      'tip': 'Recognising emotional patterns helps you understand yourself.',
    },
  ];

  // ── Streak roadmap milestones ──────────────────────────────────────────────
  static const List<Map<String, dynamic>> _milestones = [
    {'days': 1,   'label': 'Start',  'emoji': '🌱'},
    {'days': 3,   'label': '3 days', 'emoji': '🌿'},
    {'days': 7,   'label': '1 week', 'emoji': '🎯'},
    {'days': 14,  'label': '2 weeks','emoji': '💪'},
    {'days': 21,  'label': '3 weeks','emoji': '🌟'},
    {'days': 30,  'label': '1 month','emoji': '🏆'},
    {'days': 60,  'label': '2 months','emoji': '🔥'},
    {'days': 100, 'label': '100 days','emoji': '👑'},
  ];

  // ── State ──────────────────────────────────────────────────────────────────
  List<String>      _completedIds  = [];
  int               _streakCount   = 0;
  bool              _loading       = true;
  String            _today         = '';
  Map<String, bool> _taskHistory   = {};

  // ── Health Connect state ────────────────────────────────────────────────────
  HealthConnectSdkStatus _healthStatus   = HealthConnectSdkStatus.sdkUnavailable;
  HealthSummary?         _healthSummary;
  bool                   _healthLoading  = true;
  bool                   _healthHasPerms = false;
  bool                   _healthFetching = false; // guard against concurrent fetches
  Timer?                 _realtimeTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _today = _dateKey(DateTime.now());
    _loadProgress();
    _loadHealth();
    // Realtime background polling every 30 seconds
    _realtimeTimer = Timer.periodic(const Duration(seconds: 30), (_) => _loadHealth());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Re-fetch immediately when the user returns to the app
      _loadHealth();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _realtimeTimer?.cancel();
    super.dispose();
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ── Load from Firestore ────────────────────────────────────────────────────
  Future<void> _loadProgress() async {
    // Run Firestore fetch and a minimum display delay in parallel.
    // The loader always shows for at least 2.5 s so the typing animation
    // has time to play — even on fast connections.
    final results = await Future.wait([
      _fetchProgress(),
      Future.delayed(const Duration(milliseconds: 2500)),
    ]);

    final profile = results[0] as _ProfileData?;

    if (!mounted) return;
    if (profile == null) {
      setState(() => _loading = false);
      return;
    }

    setState(() {
      _completedIds = profile.completedIds;
      _streakCount  = profile.streakCount;
      _taskHistory  = profile.taskHistory;
      _loading      = false;
    });
  }

  Future<_ProfileData?> _fetchProgress() async {
    try {
      final uid = AuthService().currentUid;
      if (uid == null) return null;

      final snap = await DatabaseService().getUserProfile(uid);
      if (!snap.exists) return null;

      final data   = snap.data() as Map<String, dynamic>;
      final saved  = data['lastTaskDate'] as String?;
      final streak = data['streakCount']  as int?   ?? 0;
      final hist   = (data['taskHistory'] as Map<String, dynamic>?)
              ?.map((k, v) => MapEntry(k, v == true)) ??
          {};

      List<String> ids = [];
      if (saved == _today) {
        ids = (data['completedTasks'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [];
      } else {
        // New day — reset completed tasks
        await DatabaseService().saveUserProfile(uid, {
          'lastTaskDate': _today,
          'completedTasks': [],
        });
      }

      return _ProfileData(
        completedIds: ids,
        streakCount: streak,
        taskHistory: Map<String, bool>.from(hist),
      );
    } catch (_) {
      return null;
    }
  }

  // ── Mark a task done ───────────────────────────────────────────────────────
  Future<void> _markDone(String taskId, {bool isChat = false}) async {
    if (_completedIds.contains(taskId)) return;

    if (isChat) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const ChatScreen(showBackButton: true),
        ),
      );
      await _persistCompletion(taskId);
      return;
    }
    await _persistCompletion(taskId);
  }

  Future<void> _persistCompletion(String taskId) async {
    final updated  = [..._completedIds, taskId];
    final allDone  = updated.length == _taskDefs.length;
    final newStreak = allDone ? _streakCount + 1 : _streakCount;
    final newHist   = Map<String, bool>.from(_taskHistory);
    if (allDone) newHist[_today] = true;

    if (!mounted) return;
    setState(() {
      _completedIds = updated;
      _streakCount  = newStreak;
      _taskHistory  = newHist;
    });

    if (allDone && mounted) {
      showDialog(
        context: context,
        builder: (_) => _CelebrationDialog(streak: newStreak),
      );
    }

    try {
      final uid = AuthService().currentUid;
      if (uid != null) {
        await DatabaseService().saveUserProfile(uid, {
          'lastTaskDate': _today,
          'completedTasks': updated,
          if (allDone) 'streakCount': newStreak,
          if (allDone) 'taskHistory': newHist,
        });
      }
    } catch (_) {}
  }

  // ── Health Connect load ────────────────────────────────────────────────────
  Future<void> _loadHealth() async {
    if (_healthFetching) return; // already running — skip
    _healthFetching = true;

    final svc    = HealthService.instance;
    final status = await svc.sdkStatus();
    if (!mounted) { _healthFetching = false; return; }

    if (status != HealthConnectSdkStatus.sdkAvailable) {
      setState(() {
        _healthStatus   = status;
        _healthLoading  = false;
        _healthFetching = false;
      });
      return;
    }

    final hasPerms = await svc.hasPermissions();
    if (!mounted) { _healthFetching = false; return; }

    if (!hasPerms) {
      setState(() {
        _healthStatus   = status;
        _healthHasPerms = false;
        _healthLoading  = false;
        _healthFetching = false;
      });
      return;
    }

    final summary = await svc.fetchTodaySummary();
    if (!mounted) { _healthFetching = false; return; }
    setState(() {
      _healthStatus   = status;
      _healthSummary  = summary;
      _healthHasPerms = true;
      _healthLoading  = false;
      _healthFetching = false;
    });
  }

  Future<void> _grantHealthPermissions() async {
    if (_healthFetching) return; // prevent double-tap
    final granted = await HealthService.instance.requestPermissions();
    if (granted) {
      setState(() => _healthLoading = true);
      await _loadHealth();
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  bool _isDone(String id) => _completedIds.contains(id);

  bool _isAvailable(int index) {
    if (index == 0) return true;
    return _isDone(_taskDefs[index - 1]['id'] as String);
  }

  double get _progress =>
      _taskDefs.isEmpty ? 0 : _completedIds.length / _taskDefs.length;

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: _loading
          ? const TypingLoader(message: 'Loading your wellness journey...')
          : CustomScrollView(
              slivers: [
                _buildAppBar(context),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 130),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      _buildHealthCard(),
                      const SizedBox(height: 16),
                      _buildStreakCard(),
                      const SizedBox(height: 20),
                      _buildRoadmap(),
                      const SizedBox(height: 20),
                      _buildCalendar(),
                      const SizedBox(height: 20),
                      _buildProgressBar(),
                      const SizedBox(height: 16),
                      const Text(
                        'Today\'s Tasks',
                        style: TextStyle(
                          color: AppTheme.textLight,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...List.generate(_taskDefs.length, (i) {
                        final id = _taskDefs[i]['id'] as String;
                        return _TaskCard(
                          index: i,
                          isFirst: i == 0,
                          isLast: i == _taskDefs.length - 1,
                          task: _taskDefs[i],
                          status: _isDone(id)
                              ? _TaskStatus.done
                              : _isAvailable(i)
                                  ? _TaskStatus.available
                                  : _TaskStatus.locked,
                          onTap: _isAvailable(i)
                              ? () => _showSheet(_taskDefs[i])
                              : null,
                        );
                      }),
                    ]),
                  ),
                ),
              ],
            ),
    );
  }

  // ── AppBar with Crisis button ──────────────────────────────────────────────
  SliverAppBar _buildAppBar(BuildContext context) {
    return SliverAppBar(
      backgroundColor: AppTheme.background,
      automaticallyImplyLeading: false,
      expandedHeight: 100,
      floating: true,
      pinned: true,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16, top: 8, bottom: 8),
          child: TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CrisisSupportScreen()),
            ),
            icon: const Icon(Icons.emergency_rounded,
                color: AppTheme.error, size: 18),
            label: const Text(
              'Crisis',
              style: TextStyle(
                color: AppTheme.error,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: TextButton.styleFrom(
              backgroundColor: AppTheme.error.withOpacity(0.1),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        titlePadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        title: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Daily Wellness',
                style: TextStyle(
                    color: AppTheme.textLight,
                    fontSize: 22,
                    fontWeight: FontWeight.bold)),
            Text(_formattedDate(),
                style: const TextStyle(
                    color: AppTheme.secondary, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  // ── Health Insights card ──────────────────────────────────────────────────
  Widget _buildHealthCard() {
    // Still loading — show a compact skeleton
    if (_healthLoading) {
      return Container(
        height: 110,
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Center(
          child: TypingLoader(message: 'Loading health data...'),
        ),
      );
    }

    // Health Connect not installed
    if (_healthStatus != HealthConnectSdkStatus.sdkAvailable) {
      return _HealthBanner(
        icon: Icons.monitor_heart_outlined,
        iconColor: const Color(0xFF06B6D4),
        title: 'Personalise with Health Data',
        subtitle: 'Install Google Health Connect to see your steps, sleep & heart rate right here.',
        actionLabel: 'Download Health Connect',
        onAction: () => HealthService.instance.promptInstall(),
      );
    }

    // Permissions not granted
    if (!_healthHasPerms) {
      return _HealthBanner(
        icon: Icons.lock_open_rounded,
        iconColor: AppTheme.primary,
        title: 'Connect Your Health Data',
        subtitle: 'Grant access so ELITE AI can personalise your wellness insights.',
        actionLabel: 'Grant Access',
        onAction: _grantHealthPermissions,
      );
    }

    // Data available
    final s = _healthSummary;
    if (s == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.primary.withOpacity(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.monitor_heart_outlined,
                  color: AppTheme.primary, size: 18),
              const SizedBox(width: 6),
              const Text('Today\'s Health',
                  style: TextStyle(
                    color: AppTheme.textLight,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  )),
              const Spacer(),
              GestureDetector(
                onTap: () {
                  setState(() => _healthLoading = true);
                  _loadHealth();
                },
                child: const Icon(Icons.refresh_rounded,
                    color: AppTheme.secondary, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _HealthTile(icon: Icons.directions_walk_rounded,
                  label: 'Steps',
                  value: s.steps > 0 ? '${s.steps}' : '—',
                  color: const Color(0xFF22C55E))),
              const SizedBox(width: 10),
              Expanded(child: _HealthTile(icon: Icons.bedtime_outlined,
                  label: 'Sleep',
                  value: s.sleepFormatted,
                  color: const Color(0xFF818CF8))),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _HealthTile(icon: Icons.favorite_rounded,
                  label: 'Heart Rate',
                  value: s.avgHeartRate != null ? '${s.avgHeartRate} bpm' : '—',
                  color: const Color(0xFFF43F5E))),
              const SizedBox(width: 10),
              Expanded(child: _HealthTile(icon: Icons.local_fire_department_rounded,
                  label: 'Calories',
                  value: s.caloriesBurned > 0 ? '${s.caloriesBurned} kcal' : '—',
                  color: const Color(0xFFF97316))),
            ],
          ),
        ],
      ),
    );
  }

  // ── Streak summary card ────────────────────────────────────────────────────
  Widget _buildStreakCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primary.withOpacity(0.18),
            AppTheme.primary.withOpacity(0.06),
          ],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.primary.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          const Text('🔥', style: TextStyle(fontSize: 36)),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$_streakCount day${_streakCount == 1 ? '' : 's'} streak',
                style: const TextStyle(
                  color: AppTheme.textLight,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                _streakCount == 0
                    ? 'Complete today\'s tasks to begin!'
                    : 'Keep going — you\'re doing great!',
                style: const TextStyle(
                    color: AppTheme.secondary, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Roadmap ────────────────────────────────────────────────────────────────
  Widget _buildRoadmap() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Your Journey',
            style: TextStyle(
                color: AppTheme.textLight,
                fontSize: 15,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        SizedBox(
          height: 100,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _milestones.length,
            itemBuilder: (_, i) {
              final m     = _milestones[i];
              final days  = m['days'] as int;
              final done  = _streakCount >= days;
              final active= _streakCount >= (i > 0
                      ? (_milestones[i - 1]['days'] as int)
                      : 0) &&
                  _streakCount < days;
              return _RoadmapNode(
                emoji: m['emoji'] as String,
                label: m['label'] as String,
                done: done,
                active: active,
                isLast: i == _milestones.length - 1,
              );
            },
          ),
        ),
      ],
    );
  }

  // ── 14-day Calendar ────────────────────────────────────────────────────────
  Widget _buildCalendar() {
    final days = List.generate(14, (i) {
      final d = DateTime.now().subtract(Duration(days: 13 - i));
      final key = _dateKey(d);
      final isToday = key == _today;
      final done    = _taskHistory[key] == true;
      return _CalDay(date: d, isDone: done, isToday: isToday);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Past 14 Days',
            style: TextStyle(
                color: AppTheme.textLight,
                fontSize: 15,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: days,
        ),
      ],
    );
  }

  // ── Progress bar ───────────────────────────────────────────────────────────
  Widget _buildProgressBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Today\'s progress',
                style: TextStyle(color: AppTheme.secondary, fontSize: 13)),
            Text('${_completedIds.length} / ${_taskDefs.length}',
                style: const TextStyle(
                    color: AppTheme.primary,
                    fontSize: 13,
                    fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: _progress,
            minHeight: 8,
            backgroundColor: AppTheme.surface,
            valueColor:
                const AlwaysStoppedAnimation<Color>(AppTheme.primary),
          ),
        ),
      ],
    );
  }

  // ── Task bottom sheet ──────────────────────────────────────────────────────
  void _showSheet(Map<String, dynamic> task) {
    final id     = task['id'] as String;
    final done   = _isDone(id);
    final isChat = task['openChat'] == true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TaskSheet(
        task: task,
        isDone: done,
        onMarkDone: () {
          Navigator.pop(context);
          _markDone(id, isChat: isChat);
        },
      ),
    );
  }

  String _formattedDate() {
    final now = DateTime.now();
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    const days   = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    return '${days[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }
}

// ── Firestore result carrier ──────────────────────────────────────────────
class _ProfileData {
  final List<String> completedIds;
  final int streakCount;
  final Map<String, bool> taskHistory;

  const _ProfileData({
    required this.completedIds,
    required this.streakCount,
    required this.taskHistory,
  });
}

// ── Roadmap node ──────────────────────────────────────────────────────────
class _RoadmapNode extends StatelessWidget {
  final String emoji;
  final String label;
  final bool done;
  final bool active;
  final bool isLast;

  const _RoadmapNode({
    required this.emoji,
    required this.label,
    required this.done,
    required this.active,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done
                    ? AppTheme.primary.withOpacity(0.2)
                    : active
                        ? AppTheme.primary.withOpacity(0.08)
                        : AppTheme.surface,
                border: Border.all(
                  color: done
                      ? AppTheme.primary
                      : active
                          ? AppTheme.primary.withOpacity(0.5)
                          : AppTheme.secondary.withOpacity(0.2),
                  width: active ? 2 : 1,
                ),
              ),
              child: Center(
                child: Text(
                  done ? '✓' : emoji,
                  style: TextStyle(
                    fontSize: done ? 20 : 22,
                    color: done ? AppTheme.primary : null,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: done
                    ? AppTheme.primary
                    : active
                        ? AppTheme.textLight
                        : AppTheme.secondary.withOpacity(0.5),
                fontSize: 10,
                fontWeight: done || active
                    ? FontWeight.w600
                    : FontWeight.normal,
              ),
            ),
          ],
        ),
        if (!isLast)
          Container(
            width: 28,
            height: 2,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: done
                  ? AppTheme.primary.withOpacity(0.5)
                  : AppTheme.secondary.withOpacity(0.15),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    );
  }
}

// ── Calendar day cell ─────────────────────────────────────────────────────
class _CalDay extends StatelessWidget {
  final DateTime date;
  final bool isDone;
  final bool isToday;

  const _CalDay(
      {required this.date, required this.isDone, required this.isToday});

  @override
  Widget build(BuildContext context) {
    const dayLetters = ['M','T','W','T','F','S','S'];
    final letter = dayLetters[date.weekday - 1];

    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDone
            ? AppTheme.primary.withOpacity(0.18)
            : AppTheme.surface.withOpacity(0.6),
        border: Border.all(
          color: isToday
              ? AppTheme.primary
              : isDone
                  ? AppTheme.primary.withOpacity(0.4)
                  : Colors.transparent,
          width: isToday ? 2 : 1,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(6.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                letter,
                style: TextStyle(
                  color: isDone ? AppTheme.primary : AppTheme.secondary,
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                '${date.day}',
                style: TextStyle(
                  color: isDone
                      ? AppTheme.primary
                      : isToday
                          ? AppTheme.textLight
                          : AppTheme.secondary.withOpacity(0.6),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (isDone)
                const Text('✓', style: TextStyle(color: AppTheme.primary, fontSize: 9)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Timeline Dashed Line Painter ──────────────────────────────────────────
class _DashedLinePainter extends CustomPainter {
  final Color color;
  const _DashedLinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    var paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    var max = size.height;
    var dashWidth = 6.0;
    var dashSpace = 4.0;
    double startY = 0;

    while (startY < max) {
      canvas.drawLine(Offset(size.width / 2, startY),
          Offset(size.width / 2, startY + dashWidth), paint);
      startY += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── Task status enum ──────────────────────────────────────────────────────
enum _TaskStatus { locked, available, done }

// ── Timeline Task Card (Wysa Style) ────────────────────────────────────────
class _TaskCard extends StatelessWidget {
  final Map<String, dynamic> task;
  final _TaskStatus status;
  final VoidCallback? onTap;
  final bool isFirst;
  final bool isLast;
  final int index;

  const _TaskCard({
    required this.task,
    required this.status,
    this.onTap,
    required this.isFirst,
    required this.isLast,
    required this.index,
  });

  // Dreamy, vibrant gradients matching the Wysa aesthetic
  static const List<List<Color>> _gradients = [
    [Color(0xFF1FA2FF), Color(0xFF12D8FA)], // Oceanic cyan
    [Color(0xFF654ea3), Color(0xFF8aa8e9)], // Soft purple to periwinkle
    [Color(0xFF5f72bd), Color(0xFF9b23ea)], // Deep blue to violet
    [Color(0xFF0f2027), Color(0xFF203a43)], // Midnight teal
    [Color(0xFFc0392b), Color(0xFF8e44ad)], // Warm sunset
  ];

  @override
  Widget build(BuildContext context) {
    final isDone   = status == _TaskStatus.done;
    final isLocked = status == _TaskStatus.locked;
    final isActive = status == _TaskStatus.available;

    final nodeColor = isDone
        ? const Color(0xFF22C55E) // Green for done
        : isActive
            ? const Color(0xFFF97316) // Orange for active
            : AppTheme.secondary.withOpacity(0.4); // Grey for locked

    final gradient = _gradients[index % _gradients.length];
    
    // Parse the subtitle to extract the duration (e.g. "4-7-8 technique • 5 min")
    final subtitleRaw = task['subtitle'] as String;
    final parts = subtitleRaw.split('•');
    final duration = parts.length > 1 ? parts[1].trim() : '5 mins';

    return SizedBox(
      height: 140, // Fixed height allows the timeline to center perfectly
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Timeline Node ──
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Expanded(
                  child: isFirst
                      ? const SizedBox.shrink()
                      : CustomPaint(
                          size: const Size(double.infinity, double.infinity),
                          painter: _DashedLinePainter(color: nodeColor),
                        ),
                ),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    shape: BoxShape.circle,
                    border: Border.all(color: nodeColor, width: 3),
                  ),
                ),
                Expanded(
                  child: isLast
                      ? const SizedBox.shrink()
                      : CustomPaint(
                          size: const Size(double.infinity, double.infinity),
                          painter: _DashedLinePainter(color: isDone ? nodeColor : AppTheme.secondary.withOpacity(0.3)),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // ── Gradient Task Card ──
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isLocked
                        ? [AppTheme.surface.withOpacity(0.5), AppTheme.surface.withOpacity(0.8)]
                        : gradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: isLocked ? [] : [
                    BoxShadow(
                      color: gradient[0].withOpacity(0.3),
                      blurRadius: 15,
                      offset: const Offset(0, 8),
                    )
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    children: [
                      // Watermark Background Icon (acting as silhouette)
                      Positioned(
                        right: -20,
                        bottom: -20,
                        child: Icon(
                          task['icon'] as IconData,
                          size: 140,
                          color: Colors.white.withOpacity(isLocked ? 0.05 : 0.15),
                        ),
                      ),
                      
                      // Foreground Content
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Top Row: Duration Pill & Status Pill
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                // Duration Pill
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    duration,
                                    style: TextStyle(
                                      color: isLocked ? AppTheme.secondary : Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                
                                // Status Pill (if missing or locked)
                                if (isDone)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Text(
                                      'Done',
                                      style: TextStyle(
                                        color: Color(0xFF22C55E),
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  )
                                else if (isLocked)
                                  const Icon(Icons.lock_rounded, color: AppTheme.secondary, size: 20),
                              ],
                            ),
                            
                            const Spacer(),
                            
                            // Huge Task Title
                            Text(
                              task['title'] as String,
                              style: TextStyle(
                                color: isLocked ? AppTheme.secondary.withOpacity(0.5) : Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


// ── Task bottom sheet ─────────────────────────────────────────────────────
class _TaskSheet extends StatelessWidget {
  final Map<String, dynamic> task;
  final bool isDone;
  final VoidCallback onMarkDone;

  const _TaskSheet(
      {required this.task, required this.isDone, required this.onMarkDone});

  @override
  Widget build(BuildContext context) {
    final isChat = task['openChat'] == true;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.secondary.withOpacity(0.3),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                  color: AppTheme.primary.withOpacity(0.12),
                  shape: BoxShape.circle),
              child: Icon(task['icon'] as IconData,
                  color: AppTheme.primary, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(task['title'] as String,
                      style: const TextStyle(
                          color: AppTheme.textLight,
                          fontSize: 17,
                          fontWeight: FontWeight.bold)),
                  Text(task['subtitle'] as String,
                      style: const TextStyle(
                          color: AppTheme.secondary, fontSize: 12)),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 16),
          Text(task['description'] as String,
              style: const TextStyle(
                  color: AppTheme.textLight, fontSize: 14, height: 1.6)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primary.withOpacity(0.18)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('💡', style: TextStyle(fontSize: 15)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(task['tip'] as String,
                      style: const TextStyle(
                          color: AppTheme.secondary,
                          fontSize: 12,
                          height: 1.4)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: isDone
                ? Container(
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: AppTheme.primary.withOpacity(0.3)),
                    ),
                    child: const Center(
                      child: Text('✓ Completed',
                          style: TextStyle(
                              color: AppTheme.primary,
                              fontWeight: FontWeight.bold)),
                    ),
                  )
                : ElevatedButton(
                    onPressed: onMarkDone,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(
                      isChat ? 'Open Therapist Chat' : 'Mark as Done  ✓',
                      style: const TextStyle(
                          color: AppTheme.background,
                          fontSize: 15,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Celebration dialog ────────────────────────────────────────────────────
class _CelebrationDialog extends StatelessWidget {
  final int streak;
  const _CelebrationDialog({required this.streak});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🎉', style: TextStyle(fontSize: 52)),
            const SizedBox(height: 12),
            const Text('Day Complete!',
                style: TextStyle(
                    color: AppTheme.textLight,
                    fontSize: 22,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              'You finished all 7 tasks.\n🔥 $streak day streak — incredible!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: AppTheme.secondary, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('Amazing! 💚',
                    style: TextStyle(
                        color: AppTheme.background,
                        fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Crisis dialog (also shown from WellnessShell) ─────────────────────────
class _CrisisDialog extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.error.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.emergency_rounded,
                  color: AppTheme.error, size: 30),
            ),
            const SizedBox(height: 14),
            const Text('Need Immediate Help?',
                style: TextStyle(
                    color: AppTheme.textLight,
                    fontSize: 19,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
              'If you or someone you know is in crisis, please reach out immediately.',
              textAlign: TextAlign.center,
              style:
                  TextStyle(color: AppTheme.secondary, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 16),
            _HelpTile(
              icon: Icons.phone_rounded,
              title: 'Uganda Mental Health Helpline',
              sub: '0800 200 800  •  Free  •  24/7',
            ),
            const SizedBox(height: 8),
            _HelpTile(
              icon: Icons.local_hospital_rounded,
              title: 'Nearest Emergency Room',
              sub: 'Walk in or ask someone to take you',
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: const Text('I am safe for now',
                    style: TextStyle(
                        color: AppTheme.background,
                        fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HelpTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  const _HelpTile(
      {required this.icon, required this.title, required this.sub});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.error.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.error.withOpacity(0.2)),
      ),
      child: Row(children: [
        Icon(icon, color: AppTheme.error, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      color: AppTheme.textLight,
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
              Text(sub,
                  style: const TextStyle(
                      color: AppTheme.secondary, fontSize: 11)),
            ],
          ),
        ),
      ]),
    );
  }
}

// ── Health banner (install / permissions prompt) ───────────────────────────
class _HealthBanner extends StatelessWidget {
  final IconData icon;
  final Color    iconColor;
  final String   title;
  final String   subtitle;
  final String   actionLabel;
  final VoidCallback onAction;

  const _HealthBanner({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: iconColor.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: AppTheme.textLight,
                        fontSize: 13,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: const TextStyle(
                        color: AppTheme.secondary, fontSize: 11, height: 1.3)),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: onAction,
                  child: Text(actionLabel,
                      style: TextStyle(
                          color: iconColor,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          decoration: TextDecoration.underline,
                          decorationColor: iconColor)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Individual health metric tile ──────────────────────────────────────────
class _HealthTile extends StatelessWidget {
  final IconData icon;
  final String   label;
  final String   value;
  final Color    color;

  const _HealthTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value,
                    style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.bold)),
                Text(label,
                    style: const TextStyle(
                        color: AppTheme.secondary, fontSize: 10)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
