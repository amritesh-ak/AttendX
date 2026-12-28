import 'package:flutter/material.dart';

enum CatalogAction { choose, review }

/// Shown once after a campus timetable is ready and before any import.
class CatalogReminder extends StatelessWidget {
  const CatalogReminder({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget item(IconData icon, String heading, String detail) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, color: theme.colorScheme.primary, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(heading, style: theme.textTheme.titleSmall),
              const SizedBox(height: 3),
              Text(detail, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );

    return AlertDialog(
      scrollable: true,
      title: const Text('Check your timetable'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            item(
              Icons.checklist_rounded,
              'Department electives (DE)',
              'Uncheck any DEs you didn’t register for. Check your section and class times.',
            ),
            const SizedBox(height: 16),
            item(
              Icons.calendar_month_outlined,
              'Open electives (OE)',
              'After import, use Add subject for each OE, then Add weekly class for every day and time it meets.',
            ),
            const SizedBox(height: 16),
            item(
              Icons.science_outlined,
              'Labs and other classes',
              'Labs aren’t included. Add your batch’s weekly lab slots after import. Check for missing tutorials and PE too.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, CatalogAction.review),
          child: const Text('Review all'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, CatalogAction.choose),
          child: const Text('Choose courses'),
        ),
      ],
    );
  }
}
