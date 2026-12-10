import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/local_store.dart';
import 'package:gymmane/services/sovereign_restore_journal.dart';
import 'package:gymmane/widgets/sovereign_persistence_notice.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('prepared-only crash journal is discarded cleanly without mutating sensor DB', () async {
    final tmp = await Directory.systemTemp.createTemp('sovereign_journal_prep_');
    try {
      expect(await SovereignRestoreJournal.prepare(
        sensorV2: Uint8List.fromList([1, 2, 3, 4]),
        rootOverride: tmp,
      ), isTrue);
      var applied = false;
      final replayed = await SovereignRestoreJournal.replayIfPending(
        rootOverride: tmp,
        applyV2: (_) async => applied = true,
      );
      expect(replayed, isFalse);
      expect(applied, isFalse);
      expect(await Directory('${tmp.path}/sovereign_restore_journal').exists(), isFalse);
    } finally {
      await tmp.delete(recursive: true);
    }
  });

  test('state_committed crash journal rolls forward pending v2 sensor snapshot on next boot', () async {
    final tmp = await Directory.systemTemp.createTemp('sovereign_journal_commit_');
    try {
      final payload = Uint8List.fromList([31, 139, 8, 0, 42]);
      expect(await SovereignRestoreJournal.prepare(sensorV2: payload, rootOverride: tmp), isTrue);
      expect(await SovereignRestoreJournal.markStateCommitted(rootOverride: tmp), isTrue);
      Uint8List? replayedBytes;
      final replayed = await SovereignRestoreJournal.replayIfPending(
        rootOverride: tmp,
        applyV2: (bytes) async => replayedBytes = bytes,
      );
      expect(replayed, isTrue);
      expect(replayedBytes, payload);
      expect(await Directory('${tmp.path}/sovereign_restore_journal').exists(), isFalse);
    } finally {
      await tmp.delete(recursive: true);
    }
  });

  test('failed journal replay preserves journal and surfaces persistenceFailure', () async {
    final tmp = await Directory.systemTemp.createTemp('sovereign_journal_fail_');
    try {
      Store.instance.persistenceFailure.value = null;
      expect(await SovereignRestoreJournal.prepare(sensorV1: '{"version":1}', rootOverride: tmp), isTrue);
      expect(await SovereignRestoreJournal.markStateCommitted(rootOverride: tmp), isTrue);
      final replayed = await SovereignRestoreJournal.replayIfPending(
        rootOverride: tmp,
        applyV1: (_) async => throw StateError('disk full'),
      );
      expect(replayed, isFalse);
      expect(Store.instance.persistenceFailure.value, isNotNull);
      expect(await Directory('${tmp.path}/sovereign_restore_journal').exists(), isTrue);
    } finally {
      Store.instance.persistenceFailure.value = null;
      await tmp.delete(recursive: true);
    }
  });

  test('sweepStaleTempFiles deletes old backup/sensor temp files and keeps recent/unrelated files', () async {
    final tmp = await Directory.systemTemp.createTemp('sovereign_sweep_');
    try {
      final oldSnap = File('${tmp.path}/sovereign-heart-export-1.ndjson.gz')..writeAsBytesSync([1]);
      final oldPull = File('${tmp.path}/pull-abc.zip')..writeAsBytesSync([2]);
      final other = File('${tmp.path}/unrelated.tmp')..writeAsBytesSync([3]);
      final fresh = File('${tmp.path}/sovereign-heart-export-2.ndjson.gz')..writeAsBytesSync([4]);
      final now = DateTime.now();
      final past = now.subtract(const Duration(minutes: 30));
      await oldSnap.setLastModified(past);
      await oldPull.setLastModified(past);
      await other.setLastModified(past);

      final count = await SovereignRestoreJournal.sweepStaleTempFiles(
        tempDirOverride: tmp,
        maxAge: const Duration(minutes: 10),
        now: now,
      );
      expect(count, 2);
      expect(await oldSnap.exists(), isFalse);
      expect(await oldPull.exists(), isFalse);
      expect(await other.exists(), isTrue);
      expect(await fresh.exists(), isTrue);
    } finally {
      await tmp.delete(recursive: true);
    }
  });

  testWidgets('SovereignPersistenceNotice renders actionable Restore button and clears on recovery', (tester) async {
    final failure = ValueNotifier<String?>('write failed');
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      home: SovereignPersistenceNotice(
        failure: failure,
        onRestore: () async {
          tapped = true;
          failure.value = null;
          return true;
        },
        child: const Scaffold(body: Text('AppBody')),
      ),
    ));
    expect(find.textContaining('Saving is not confirmed'), findsOneWidget);
    expect(find.text('Restore backup'), findsOneWidget);
    await tester.tap(find.text('Restore backup'));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
    expect(find.textContaining('Saving is not confirmed'), findsNothing);
    expect(find.text('AppBody'), findsOneWidget);
    failure.dispose();
  });
}
