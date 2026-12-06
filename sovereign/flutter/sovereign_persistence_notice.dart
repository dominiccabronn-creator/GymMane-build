import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Persistent, non-dismissible warning while local writes are not confirmed.
/// Do not show the raw exception or any stored health information.
class SovereignPersistenceNotice extends StatelessWidget {
  const SovereignPersistenceNotice({super.key, required this.failure, required this.child});

  final ValueListenable<String?> failure;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
    valueListenable: failure,
    child: child,
    builder: (context, problem, child) {
      if (problem == null) return child!;
      final ro = Localizations.localeOf(context).languageCode == 'ro';
      final message = ro
          ? 'Salvarea nu este confirmată. Nu dezinstala aplicația. Verifică o copie de siguranță.'
          : 'Saving is not confirmed. Do not uninstall the app. Verify a backup.';
      return Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.errorContainer,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(message, style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  )),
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
