import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/smart_rest_advisor.dart';

void main() {
  test('returns none when not resting or HR signal is missing/invalid', () {
    expect(
      SmartRestAdvisor.assess(
        restRemainingSec: null,
        signalValid: true,
        bpm: 130,
        personalCeiling: 160,
      ).state,
      SmartRestState.none,
    );
    expect(
      SmartRestAdvisor.assess(
        restRemainingSec: 45,
        signalValid: false,
        bpm: 130,
        personalCeiling: 160,
      ).state,
      SmartRestState.none,
    );
    expect(
      SmartRestAdvisor.assess(
        restRemainingSec: 45,
        signalValid: true,
        bpm: 10,
        personalCeiling: 160,
      ).state,
      SmartRestState.none,
    );
  });

  test('ceiling caution overrides observed drop during rest', () {
    final res = SmartRestAdvisor.assess(
      restRemainingSec: 30,
      signalValid: true,
      bpm: 165,
      personalCeiling: 160,
      observedDropBpm: 20,
    );
    expect(res.state, SmartRestState.aboveCeiling);
    expect(res.bpm, 165);
  });

  test('distinguishes observed drop >=12 bpm from settling state', () {
    final dropped = SmartRestAdvisor.assess(
      restRemainingSec: 25,
      signalValid: true,
      bpm: 118,
      personalCeiling: 160,
      observedDropBpm: 18,
    );
    expect(dropped.state, SmartRestState.observedDrop);
    expect(dropped.dropBpm, 18);

    final settling = SmartRestAdvisor.assess(
      restRemainingSec: 50,
      signalValid: true,
      bpm: 132,
      personalCeiling: 160,
      observedDropBpm: 6,
    );
    expect(settling.state, SmartRestState.settling);
    expect(SmartRestAdvisor.formatRest(75), '01:15');
  });
}
