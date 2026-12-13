import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/calendar.dart';
import 'core/providers.dart';
import 'core/reminders.dart';
import 'core/platform.dart';
import 'core/repository.dart';
import 'features/product_screens.dart';
import 'features/screens.dart';
import 'features/appearance.dart';
import 'core/app_updates.dart';

String _computeReminderPlan((SemesterSnapshot, DateTime) input) =>
    reminderPlan(input.$1, input.$2);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadAppearance();
  runApp(const ProviderScope(child: AttendX()));
}

class AttendX extends ConsumerStatefulWidget {
  const AttendX({super.key});
  @override
  ConsumerState<AttendX> createState() => _AttendXState();
}

class _AttendXState extends ConsumerState<AttendX> with WidgetsBindingObserver {
  late final GoRouter _router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
      GoRoute(path: '/subjects', builder: (_, _) => const SubjectsScreen()),
      GoRoute(path: '/history', redirect: (_, _) => '/subjects'),
      GoRoute(path: '/settings', builder: (_, _) => const DataSettingsScreen()),
      GoRoute(path: '/pending', builder: (_, _) => const PendingScreen()),
      GoRoute(path: '/setup', builder: (_, _) => const SetupScreen()),
      GoRoute(
        path: '/timetable',
        builder: (_, state) => TimetableScreen(
          subjectId: int.tryParse(state.uri.queryParameters['subject'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/subject/:id/history',
        builder: (_, state) => SubjectHistoryScreen(
          id: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
          initialPending: state.uri.queryParameters['pending'] == '1',
        ),
      ),
      GoRoute(
        path: '/subject/:id',
        builder: (_, state) => SubjectScreen(
          id: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
        ),
      ),
    ],
  );
  late final Timer _timer;
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  String _day = dayKey(DateTime.now());
  DateTime _lastCheck = DateTime.now();
  bool _foreground = true;
  int? _lastOffset;
  int _reminderGeneration = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_checkUpdate());
      }
    });
  }

  void _refreshIfNewDay() {
    final today = dayKey(DateTime.now());
    if (_day != today) {
      _day = today;
      ref.invalidate(snapshotProvider);
    }
  }

  void _tick() {
    if (!_foreground) {
      return;
    }
    final now = DateTime.now();
    final previous = _lastCheck;
    _lastCheck = now;
    final offset = now.timeZoneOffset.inMinutes;
    final clockChanged =
        now.isBefore(previous) ||
        now.difference(previous).inSeconds > 90 ||
        (_lastOffset != null && _lastOffset != offset);
    _lastOffset = offset;
    if (_day != dayKey(now)) {
      _refreshIfNewDay();
      ref.invalidate(clockProvider);
      return;
    }
    if (clockChanged) {
      ref.invalidate(snapshotProvider);
      ref.invalidate(clockProvider);
      return;
    }
    final data = ref.read(snapshotProvider).asData?.value;
    if (data != null &&
        data.lectures.any(
          (row) =>
              row.status != 'cancelled' &&
              (hasStarted(row.day, row.startMinute, previous) !=
                      hasStarted(row.day, row.startMinute, now) ||
                  hasEnded(row.day, row.endMinute, previous) !=
                      hasEnded(row.day, row.endMinute, now)),
        )) {
      unawaited(_syncReminders(data));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _lastCheck = DateTime.now();
      _refreshIfNewDay();
      ref.invalidate(clockProvider);
      ref.invalidate(snapshotProvider);
      unawaited(_checkUpdate());
    }
  }

  bool _checkingUpdate = false;
  Future<void> _checkUpdate() async {
    if (_checkingUpdate) {
      return;
    }
    _checkingUpdate = true;
    try {
      if (!await AttendXPlatform.claimDailyUpdateCheck()) {
        return;
      }
      final result = await checkAppUpdate();
      if (!mounted || !_foreground || !result.available) {
        return;
      }
      final messenger = _messenger.currentState;
      messenger?.showSnackBar(
        SnackBar(
          content: Text('AttendX ${result.release!.version} is available.'),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: 'Details',
            onPressed: () {
              if (mounted) {
                _router.push('/settings');
              }
            },
          ),
        ),
      );
    } catch (_) {
      /* Offline or unpublished release: do not interrupt app use. */
    } finally {
      _checkingUpdate = false;
    }
  }

  Future<void> _syncReminders(SemesterSnapshot data) async {
    final generation = ++_reminderGeneration;
    try {
      final options = await AttendXPlatform.reminderOptions();
      if (!mounted || generation != _reminderGeneration) {
        return;
      }
      final plan = options.mask == 0
          ? '[]'
          : await compute(_computeReminderPlan, (data, DateTime.now()));
      if (mounted && generation == _reminderGeneration) {
        await AttendXPlatform.syncReminders(plan);
      }
    } catch (_) {
      /* Android integration must not block attendance. */
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  ThemeData _theme(Brightness brightness) {
    final light = brightness == Brightness.light;
    final base = ColorScheme.fromSeed(
      seedColor: const Color(0xFF087C48),
      brightness: brightness,
    );
    final scheme = light
        ? base.copyWith(
            surface: Colors.white,
            primary: const Color(0xFF087C48),
            onPrimary: Colors.white,
            outlineVariant: const Color(0xFFE4E7E5),
          )
        : base;
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarThemeData(
        centerTitle: false,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          minimumSize: const Size(0, 44),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          minimumSize: const Size(0, 44),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(snapshotProvider, (_, value) {
      final data = value.asData?.value;
      if (data != null) {
        unawaited(_syncReminders(data));
      }
    });
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appThemeMode,
      builder: (context, mode, _) => MaterialApp.router(
        themeMode: mode,
        title: 'AttendX',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messenger,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        routerConfig: _router,
      ),
    );
  }
}
