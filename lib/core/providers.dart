import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'database.dart';
import 'repository.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => unawaited(db.close()));
  return db;
});
final repositoryProvider = Provider<AttendanceRepository>(
  (ref) => AttendanceRepository(ref.watch(databaseProvider)),
);
final snapshotProvider = FutureProvider<SemesterSnapshot>(
  (ref) => ref.watch(repositoryProvider).load(DateTime.now()),
);
final clockProvider = StreamProvider<DateTime>((ref) async* {
  yield DateTime.now();
  yield* Stream.periodic(const Duration(seconds: 30), (_) => DateTime.now());
});
