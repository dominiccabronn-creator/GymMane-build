/// Conservative, advisory-only rest timer status combining live Polar HR
/// with an active wall-clock rest countdown. Never auto-overrides rest timers
/// and makes no clinical or muscular-readiness claims.
enum SmartRestState { none, aboveCeiling, observedDrop, settling }

class SmartRestStatus {
  const SmartRestStatus({
    required this.state,
    this.restRemainingSec,
    this.bpm,
    this.dropBpm,
  });

  final SmartRestState state;
  final int? restRemainingSec;
  final int? bpm;
  final int? dropBpm;
}

class SmartRestAdvisor {
  static SmartRestStatus assess({
    required int? restRemainingSec,
    required bool signalValid,
    required int? bpm,
    required int? personalCeiling,
    int? observedDropBpm,
  }) {
    if (restRemainingSec == null || restRemainingSec <= 0) {
      return const SmartRestStatus(state: SmartRestState.none);
    }
    if (!signalValid || bpm == null || bpm < 20 || bpm > 250) {
      return SmartRestStatus(
        state: SmartRestState.none,
        restRemainingSec: restRemainingSec,
      );
    }
    if (personalCeiling != null && personalCeiling > 0 && bpm >= personalCeiling) {
      return SmartRestStatus(
        state: SmartRestState.aboveCeiling,
        restRemainingSec: restRemainingSec,
        bpm: bpm,
        dropBpm: observedDropBpm,
      );
    }
    if (observedDropBpm != null && observedDropBpm >= 12) {
      return SmartRestStatus(
        state: SmartRestState.observedDrop,
        restRemainingSec: restRemainingSec,
        bpm: bpm,
        dropBpm: observedDropBpm,
      );
    }
    return SmartRestStatus(
      state: SmartRestState.settling,
      restRemainingSec: restRemainingSec,
      bpm: bpm,
      dropBpm: observedDropBpm,
    );
  }

  static String formatRest(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    final m = s ~/ 60;
    final rem = s % 60;
    return '${m.toString().padLeft(2, '0')}:${rem.toString().padLeft(2, '0')}';
  }
}
