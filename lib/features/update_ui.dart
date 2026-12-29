import 'package:flutter/material.dart';
import '../core/app_updates.dart';
import '../core/platform.dart';

Future<void> showAppUpdate(BuildContext context, AppUpdateResult result) async {
  final release = result.release;
  if (release == null || !result.available) {
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text('AttendX ${release.version} is available'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              release.notes.isEmpty
                  ? 'A new version is ready to download.'
                  : release.notes,
            ),
            const SizedBox(height: 12),
            Text(
              result.installed.debug
                  ? 'You have a debug build. Export an attendance backup before replacing it with a release build; a different signing key may require uninstalling first.'
                  : 'Export an attendance backup before updating. Android will verify the signature and ask you to approve installation.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: () async {
            try {
              await AttendXPlatform.openPublicLink(release.url);
              if (dialog.mounted) {
                Navigator.pop(dialog);
              }
            } catch (_) {
              if (dialog.mounted) {
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  const SnackBar(
                    content: Text('Could not open the download. Try again.'),
                  ),
                );
              }
            }
          },
          child: const Text('Download APK'),
        ),
      ],
    ),
  );
}

class AppUpdateTile extends StatefulWidget {
  const AppUpdateTile({super.key});
  @override
  State<AppUpdateTile> createState() => _AppUpdateTileState();
}

class _AppUpdateTileState extends State<AppUpdateTile> {
  InstalledApp? _installed;
  AppUpdateResult? _result;
  bool _busy = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    _result = lastAppUpdate;
    _installed = _result?.installed;
    if (_result?.available == true) {
      _message = 'New version ${_result!.release!.version} available';
    }
    _read();
  }

  Future<void> _read() async {
    try {
      final installed = await InstalledApp.read();
      if (mounted) {
        setState(() => _installed = installed);
      }
    } catch (_) {
      /* Android-only metadata. */
    }
  }

  Future<void> _check() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await checkAppUpdate();
      if (!mounted) {
        return;
      }
      setState(() {
        _result = result;
        _installed = result.installed;
        _message = result.available
            ? 'New version ${result.release!.version} available'
            : result.release == null
            ? 'No public release has been published yet.'
            : 'You are up to date.';
      });
      if (result.available) {
        await showAppUpdate(context, result);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _message = appUpdateErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text('AttendX ${_installed?.version ?? ''}'),
          subtitle: Text(
            _installed == null
                ? 'Offline-first attendance tracker'
                : 'Build ${_installed!.build}${_installed!.debug ? ' · Debug' : ''}',
          ),
        ),
        ListTile(
          leading: const Icon(Icons.system_update),
          title: const Text('Check for updates'),
          subtitle: Text(_message ?? 'Check the official release channel'),
          enabled: !_busy,
          trailing: _busy
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.chevron_right),
          onTap: _busy ? null : _check,
        ),
        if (_result?.available == true)
          ListTile(
            title: const Text('What’s new'),
            subtitle: Text(_result!.release!.notes),
            onTap: () => showAppUpdate(context, _result!),
          ),
        ListTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: const Text('Report a bug'),
          subtitle: const Text(
            'Send a private report without attendance records.',
          ),
          onTap: () async {
            try {
              await AttendXPlatform.openPublicLink(
                'https://attendx-web.pages.dev/contact#bug',
              );
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Could not open the report form.'),
                  ),
                );
              }
            }
          },
        ),
      ],
    ),
  );
}
