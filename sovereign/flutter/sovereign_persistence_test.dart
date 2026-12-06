import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('stored state distinguishes malformed JSON from valid objects', () {
    expect(Store.validStoredState(null), isTrue);
    expect(Store.validStoredState('{}'), isTrue);
    expect(Store.validStoredState('{"sessions":[]}'), isTrue);
    expect(Store.validStoredState(''), isFalse);
    expect(Store.validStoredState('null'), isFalse);
    expect(Store.validStoredState('[]'), isFalse);
    expect(Store.validStoredState('{"sessions":'), isFalse);
  });

  test('checked writes complete in order and preserve latest state', () async {
    SharedPreferences.setMockInitialValues({});
    final store = Store.instance;
    await store.init();
    final first = store.saveChecked({'profile': {'name': 'first'}});
    final second = store.saveChecked({'profile': {'name': 'second'}});
    expect(store.load()['profile'], {'name': 'second'});
    expect(await first, isTrue);
    expect(await second, isTrue);
    expect(store.load()['profile'], {'name': 'second'});
    expect(store.persistenceFailure.value, isNull);
  });

  test('invalid raw substitution returns failure instead of writing malformed JSON', () async {
    final store = Store.instance;
    expect(await store.saveChecked({'sessions': Store.rawMark('sessions')},
      raw: {'sessions': '['}), isFalse);
    expect(store.persistenceFailure.value, isNotNull);
  });
}
