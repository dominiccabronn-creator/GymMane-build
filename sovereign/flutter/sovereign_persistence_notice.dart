import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Persistent, non-dismissible warning while local writes are not confirmed.
/// Do not show the raw exception or any stored health information.
class SovereignPersistenceNotice extends StatefulWidget {
  const SovereignPersistenceNotice({
    super.key,
    required this.failure,
    required this.child,
    this.onRestore,
  });

  final ValueListenable<String?> failure;
  final Widget child;
  final Future<bool> Function()? onRestore;

  @override
  State<SovereignPersistenceNotice> createState() =>
      _SovereignPersistenceNoticeState();
}

class _SovereignPersistenceNoticeState extends State<SovereignPersistenceNotice> {
  bool _busy = false;
  String? _status;

  Future<void> _handleRestore(bool ro) async {
    final action = widget.onRestore;
    if (action == null || _busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    var ok = false;
    try {
      ok = await action();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = ok
          ? (ro ? 'Backup restaurat.' : 'Backup restored.')
          : (ro
              ? 'Restaurarea backup-ului nu a reușit.'
              : 'Backup restore failed.');
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: widget.failure,
        child: widget.child,
        builder: (context, problem, child) {
          if (problem == null) return child!;
          final ro = Localizations.localeOf(context).languageCode == 'ro';
          final message = ro
              ? 'Salvarea nu este confirmată. Nu dezinstala aplicația. Verifică o copie de siguranță.'
              : 'Saving is not confirmed. Do not uninstall the app. Verify a backup.';
          final restoreLabel = ro ? 'Restaurează backup' : 'Restore backup';
          final cs = Theme.of(context).colorScheme;
          return Column(
            children: [
              Material(
                color: cs.errorContainer,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Semantics(
                      liveRegion: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            message,
                            style: TextStyle(color: cs.onErrorContainer),
                          ),
                          if (widget.onRestore != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                OutlinedButton(
                                  onPressed:
                                      _busy ? null : () => _handleRestore(ro),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                    foregroundColor: cs.onErrorContainer,
                                    side: BorderSide(
                                      color: cs.onErrorContainer,
                                    ),
                                  ),
                                  child: Text(_busy ? '...' : restoreLabel),
                                ),
                                if (_status != null) ...[
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _status!,
                                      style: TextStyle(
                                        color: cs.onErrorContainer,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: child!),
            ],
          );
        },
      );
}
