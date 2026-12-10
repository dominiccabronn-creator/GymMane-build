import 'dart:math' as math;

/// Pure-Dart 2D articulated skeleton kinematics, tempo synchronization, and
/// publication-gate validation for the Sovereign Exercise Animation Engine.
///
/// Zero Flutter UI imports so unit tests can validate every biomechanical
/// invariant offline without a widget host.

enum MotionKind { dynamicRep, staticHold, cyclicGait }

enum MotionAngle { side, front }

enum MotionPhase { eccentric, bottomPause, concentric, topPause, isometric, cyclic }

enum MotionProp {
  flatBenchBarbell,
  flatBenchDumbbells,
  inclineBenchBarbell,
  floorMat,
  squatBarbell,
  deadliftBarbell,
  rdlBarbell,
  bentRowBarbell,
  seatedCableRow,
  latPulldown,
  pullupBar,
  dumbbells,
  cablePushdown,
  legPressMachine,
  legExtensionMachine,
  seatedLegCurlMachine,
  hipThrustBench,
  splitSquatBench,
  calfRaiseBlock,
  kettlebells,
  treadmill,
  stationaryBike,
}

/// Normalized 2D joint coordinate in `[0.0, 1.0] x [0.0, 1.0]`.
class RigPt {
  const RigPt(this.x, this.y);
  final double x;
  final double y;

  bool get valid => x.isFinite && y.isFinite && x >= 0.02 && x <= 0.98 && y >= 0.02 && y <= 0.98;

  double distanceTo(RigPt other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  static RigPt lerp(RigPt a, RigPt b, double t) =>
      RigPt(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t);

  RigPt mirroredX() => RigPt(1.0 - x, y);
}

/// 14-joint normalized human rig (`sovereign_2d_14j`).
class RigPose {
  const RigPose({
    required this.head,
    required this.neck,
    required this.shL,
    required this.shR,
    required this.elL,
    required this.elR,
    required this.wrL,
    required this.wrR,
    required this.hipL,
    required this.hipR,
    required this.knL,
    required this.knR,
    required this.anL,
    required this.anR,
  });

  final RigPt head;
  final RigPt neck;
  final RigPt shL;
  final RigPt shR;
  final RigPt elL;
  final RigPt elR;
  final RigPt wrL;
  final RigPt wrR;
  final RigPt hipL;
  final RigPt hipR;
  final RigPt knL;
  final RigPt knR;
  final RigPt anL;
  final RigPt anR;

  List<RigPt> get allJoints => <RigPt>[
        head,
        neck,
        shL,
        shR,
        elL,
        elR,
        wrL,
        wrR,
        hipL,
        hipR,
        knL,
        knR,
        anL,
        anR,
      ];

  /// Validates joint bounds and ensures core anatomical bone segments are non-degenerate.
  bool get valid {
    if (!allJoints.every((p) => p.valid)) return false;
    final torso = neck.distanceTo(RigPt.lerp(hipL, hipR, 0.5));
    if (torso < 0.04) return false;
    final bones = <double>[
      head.distanceTo(neck),
      shL.distanceTo(elL),
      elL.distanceTo(wrL),
      shR.distanceTo(elR),
      elR.distanceTo(wrR),
      hipL.distanceTo(knL),
      knL.distanceTo(anL),
      hipR.distanceTo(knR),
      knR.distanceTo(anR),
    ];
    return bones.every((len) => len >= 0.025 && len <= 0.55);
  }

  /// Mirrors left/right limbs across `x = 0.5` for unilateral front-view side toggle.
  RigPose mirroredHorizontal() => RigPose(
        head: head.mirroredX(),
        neck: neck.mirroredX(),
        shL: shR.mirroredX(),
        shR: shL.mirroredX(),
        elL: elR.mirroredX(),
        elR: elL.mirroredX(),
        wrL: wrR.mirroredX(),
        wrR: wrL.mirroredX(),
        hipL: hipR.mirroredX(),
        hipR: hipL.mirroredX(),
        knL: knR.mirroredX(),
        knR: knL.mirroredX(),
        anL: anR.mirroredX(),
        anR: anL.mirroredX(),
      );

  static double smoothstep(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
  }

  static RigPose lerp(RigPose a, RigPose b, double t) {
    final e = smoothstep(t);
    return RigPose(
      head: RigPt.lerp(a.head, b.head, e),
      neck: RigPt.lerp(a.neck, b.neck, e),
      shL: RigPt.lerp(a.shL, b.shL, e),
      shR: RigPt.lerp(a.shR, b.shR, e),
      elL: RigPt.lerp(a.elL, b.elL, e),
      elR: RigPt.lerp(a.elR, b.elR, e),
      wrL: RigPt.lerp(a.wrL, b.wrL, e),
      wrR: RigPt.lerp(a.wrR, b.wrR, e),
      hipL: RigPt.lerp(a.hipL, b.hipL, e),
      hipR: RigPt.lerp(a.hipR, b.hipR, e),
      knL: RigPt.lerp(a.knL, b.knL, e),
      knR: RigPt.lerp(a.knR, b.knR, e),
      anL: RigPt.lerp(a.anL, b.anL, e),
      anR: RigPt.lerp(a.anR, b.anR, e),
    );
  }

  /// Elliptical crank-driven pose interpolation for Stationary Bike (`cycling`).
  static RigPose stationaryBikeAt(RigPose base, double cycleProgress, {required bool front}) {
    final theta = cycleProgress * math.pi * 2.0;
    if (!front) {
      const hubX = 0.63;
      const hubY = 0.77;
      const rX = 0.085;
      const rY = 0.085;
      final anL = RigPt(hubX + math.cos(theta) * rX, hubY + math.sin(theta) * rY);
      final anR = RigPt(hubX + math.cos(theta + math.pi) * rX, hubY + math.sin(theta + math.pi) * rY);
      final knL = _solveTwoBoneKnee(base.hipL, anL, 0.22, 0.22, forwardDir: 1.0);
      final knR = _solveTwoBoneKnee(base.hipR, anR, 0.22, 0.22, forwardDir: 1.0);
      return RigPose(
        head: base.head,
        neck: base.neck,
        shL: base.shL,
        shR: base.shR,
        elL: base.elL,
        elR: base.elR,
        wrL: base.wrL,
        wrR: base.wrR,
        hipL: base.hipL,
        hipR: base.hipR,
        knL: knL,
        knR: knR,
        anL: anL,
        anR: anR,
      );
    }
    final dyL = math.sin(theta) * 0.075;
    final dyR = math.sin(theta + math.pi) * 0.075;
    return RigPose(
      head: base.head,
      neck: base.neck,
      shL: base.shL,
      shR: base.shR,
      elL: base.elL,
      elR: base.elR,
      wrL: base.wrL,
      wrR: base.wrR,
      hipL: base.hipL,
      hipR: base.hipR,
      knL: RigPt(base.knL.x, base.knL.y + dyL * 0.75),
      knR: RigPt(base.knR.x, base.knR.y + dyR * 0.75),
      anL: RigPt(base.anL.x, base.anL.y + dyL),
      anR: RigPt(base.anR.x, base.anR.y + dyR),
    );
  }

  static RigPt _solveTwoBoneKnee(
    RigPt hip,
    RigPt ankle,
    double thigh,
    double shin, {
    required double forwardDir,
  }) {
    final dx = ankle.x - hip.x;
    final dy = ankle.y - hip.y;
    final rawDist = math.sqrt(dx * dx + dy * dy).clamp(0.05, thigh + shin - 0.005);
    final cosA = ((thigh * thigh + rawDist * rawDist - shin * shin) / (2.0 * thigh * rawDist))
        .clamp(-1.0, 1.0);
    final baseAng = math.atan2(dy, dx);
    final bend = math.acos(cosA);
    final ang = baseAng - forwardDir * bend;
    return RigPt(
      (hip.x + math.cos(ang) * thigh).clamp(0.05, 0.95),
      (hip.y + math.sin(ang) * thigh).clamp(0.05, 0.95),
    );
  }
}

/// Four-phase rep tempo `(eccentric, bottomPause, concentric, topPause)` in seconds.
class MotionTempo {
  const MotionTempo(this.eccentric, this.bottomPause, this.concentric, this.topPause);

  final int eccentric;
  final int bottomPause;
  final int concentric;
  final int topPause;

  int get totalSeconds => eccentric + bottomPause + concentric + topPause;
  bool get valid =>
      eccentric >= 0 &&
      bottomPause >= 0 &&
      concentric >= 0 &&
      topPause >= 0 &&
      totalSeconds > 0;

  String get code => '$eccentric-$bottomPause-$concentric-$topPause';

  /// Parses `PlannedSet.tempo` (`"3-1-1-0"`), falling back cleanly on invalid/null input.
  static MotionTempo parse(String? raw, MotionTempo fallback) {
    if (raw == null) return fallback;
    final trimmed = raw.trim();
    if (!RegExp(r'^[0-9]-[0-9]-[0-9]-[0-9]$').hasMatch(trimmed)) return fallback;
    final parts = trimmed.split('-').map(int.parse).toList();
    final parsed = MotionTempo(parts[0], parts[1], parts[2], parts[3]);
    return parsed.valid ? parsed : fallback;
  }

  /// Computes playback cycle duration in milliseconds for `speed` clamped to `[0.5, 1.5]`.
  int cycleMilliseconds(MotionKind kind, {double speed = 1.0}) {
    final s = speed.isFinite ? speed.clamp(0.5, 1.5) : 1.0;
    final baseSec = switch (kind) {
      MotionKind.staticHold => 3.2,
      MotionKind.cyclicGait => 1.35,
      MotionKind.dynamicRep => totalSeconds.clamp(2, 16).toDouble(),
    };
    return (baseSec * 1000.0 / s).round().clamp(500, 32000);
  }
}

class MotionEvaluation {
  const MotionEvaluation({
    required this.phase,
    required this.poseT,
    required this.tension,
    required this.cycleProgress,
  });

  final MotionPhase phase;
  final double poseT;
  final double tension;
  final double cycleProgress;
}

class MotionAngleSpec {
  const MotionAngleSpec({
    required this.start,
    required this.end,
    required this.prop,
  });

  final RigPose start;
  final RigPose end;
  final MotionProp prop;

  bool get valid => start.valid && end.valid;
}

/// Complete exercise animation specification with explicit publication & QA metadata.
class MotionSpec {
  const MotionSpec({
    required this.id,
    required this.name,
    required this.kind,
    required this.defaultTempo,
    required this.primaryMuscles,
    required this.secondaryMuscles,
    required this.side,
    required this.front,
    this.unilateral = false,
    this.reviewed = true,
    this.qaStatus = 'pilot_25_v1',
    this.reviewer = 'GymMane Sovereign Biomechanics Pilot',
    this.rights = 'Original procedural 2D rig — GymMane Sovereign (GPL-3.0)',
  });

  final String id;
  final String name;
  final MotionKind kind;
  final MotionTempo defaultTempo;
  final List<String> primaryMuscles;
  final List<String> secondaryMuscles;
  final MotionAngleSpec side;
  final MotionAngleSpec front;
  final bool unilateral;
  final bool reviewed;
  final String qaStatus;
  final String reviewer;
  final String rights;

  /// Enforces MOTION-4.0.md publication gate before any animation can be rendered.
  bool get isPublishable =>
      reviewed &&
      id.isNotEmpty &&
      name.isNotEmpty &&
      reviewer.isNotEmpty &&
      rights.isNotEmpty &&
      primaryMuscles.isNotEmpty &&
      defaultTempo.valid &&
      side.valid &&
      front.valid;

  MotionAngleSpec angle(MotionAngle a) => a == MotionAngle.side ? side : front;

  /// Evaluates `(phase, poseT, tension)` for normalized cycle progress `u ∈ [0.0, 1.0)`.
  MotionEvaluation evaluate(double rawProgress, {MotionTempo? tempoOverride}) {
    final u = rawProgress.isFinite ? rawProgress.clamp(0.0, 1.0) : 0.0;
    if (kind == MotionKind.staticHold) {
      final breath = 0.5 - 0.5 * math.cos(u * math.pi * 2.0);
      return MotionEvaluation(
        phase: MotionPhase.isometric,
        poseT: breath,
        tension: 0.72 + 0.18 * breath,
        cycleProgress: u,
      );
    }
    if (kind == MotionKind.cyclicGait) {
      final half = u < 0.5 ? u * 2.0 : (1.0 - u) * 2.0;
      return MotionEvaluation(
        phase: MotionPhase.cyclic,
        poseT: half,
        tension: 0.55 + 0.35 * math.sin(u * math.pi * 2.0).abs(),
        cycleProgress: u,
      );
    }

    final tempo = tempoOverride != null && tempoOverride.valid ? tempoOverride : defaultTempo;
    final total = tempo.totalSeconds.toDouble();
    final sec = u * total;
    final e = tempo.eccentric.toDouble();
    final b = tempo.bottomPause.toDouble();
    final c = tempo.concentric.toDouble();

    if (e > 0 && sec < e) {
      final t = (sec / e).clamp(0.0, 1.0);
      return MotionEvaluation(
        phase: MotionPhase.eccentric,
        poseT: t,
        tension: 0.45 + 0.45 * t,
        cycleProgress: u,
      );
    }
    if (b > 0 && sec < e + b) {
      return MotionEvaluation(
        phase: MotionPhase.bottomPause,
        poseT: 1.0,
        tension: 0.95,
        cycleProgress: u,
      );
    }
    if (c > 0 && sec < e + b + c) {
      final t = ((sec - e - b) / c).clamp(0.0, 1.0);
      return MotionEvaluation(
        phase: MotionPhase.concentric,
        poseT: 1.0 - t,
        tension: 0.95 - 0.35 * t,
        cycleProgress: u,
      );
    }
    return MotionEvaluation(
      phase: MotionPhase.topPause,
      poseT: 0.0,
      tension: 0.35,
      cycleProgress: u,
    );
  }

  /// Resolves the interpolated 14-joint pose at progress `u ∈ [0.0, 1.0]`.
  RigPose poseAt(
    MotionAngle view,
    double rawProgress, {
    MotionTempo? tempoOverride,
    bool rightSide = false,
  }) {
    final spec = angle(view);
    final eval = evaluate(rawProgress, tempoOverride: tempoOverride);
    RigPose pose;
    if (spec.prop == MotionProp.stationaryBike) {
      pose = RigPose.stationaryBikeAt(
        spec.start,
        eval.cycleProgress,
        front: view == MotionAngle.front,
      );
    } else {
      pose = RigPose.lerp(spec.start, spec.end, eval.poseT);
    }
    if (unilateral && rightSide && view == MotionAngle.front) {
      return pose.mirroredHorizontal();
    }
    return pose;
  }
}
