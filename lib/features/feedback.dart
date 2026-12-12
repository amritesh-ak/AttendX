import 'dart:async';
import 'package:flutter/material.dart';

const attendanceFeedbackDuration = Duration(seconds: 3);
final _expiry = Expando<Timer>();

/// Attendance feedback is transient, even when Android requests persistent
/// action snackbars. Keep only one notice and one undo action at a time.
void showAttendanceFeedback(
  ScaffoldMessengerState messenger,
  String message, {
  VoidCallback? undo,
}) {
  if (!messenger.mounted) {
    return;
  }
  _expiry[messenger]?.cancel();
  messenger.clearSnackBars();
  messenger.removeCurrentSnackBar();
  final controller = messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: attendanceFeedbackDuration,
      behavior: SnackBarBehavior.floating,
      dismissDirection: DismissDirection.horizontal,
      action: undo == null
          ? null
          : SnackBarAction(label: 'Undo', onPressed: undo),
    ),
  );
  final timer = Timer(attendanceFeedbackDuration, () {
    if (messenger.mounted) {
      messenger.removeCurrentSnackBar();
    }
  });
  _expiry[messenger] = timer;
  unawaited(
    controller.closed.then<void>((_) {
      timer.cancel();
      if (identical(_expiry[messenger], timer)) {
        _expiry[messenger] = null;
      }
    }),
  );
}
