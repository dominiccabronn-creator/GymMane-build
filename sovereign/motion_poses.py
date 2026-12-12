"""Generate compact joint samples for the offline Flutter painter at patch time.

Side view, facing right. Origin at ankle height, positive y down. Sample the
movement once in space so playback can vary tempo without changing geometry.
"""
from math import asin, cos, sin, sqrt, pi

# slug: (trajectory, equipment)
MOVES = {
    'squat': ('squat', 'bar'),
    'bodyweight-squat': ('parallel', 'none'),
    'deep-squat': ('deep', 'none'),
    'dumbbell-squat': ('squat', 'bells'),
    'deadlift': ('pull', 'bar'),
    'romanian-deadlift': ('hinge', 'bar'),
    'dumbbell-romanian-deadlift': ('hinge', 'bells'),
    'bodyweight-romanian-deadlift': ('hinge', 'none'),
    'push-up': ('push', 'none'),
    'plank': ('hold', 'none'),
    'bench-press': ('press', 'bar'),
    'dumbbell-bench-press': ('press', 'bells'),
}


def extend(point, length, angle):
    return point[0] + length * sin(angle), point[1] - length * cos(angle)


def pose(move, gear, t):
    ankle = (0, 0)
    if move in ('push', 'hold'):
        ankle = (0, -9)
        angle = pi / 2 - (0.13 if move == 'hold' else .345 - .30 * t)
        knee = extend(ankle, 43, angle)
        hip = extend(knee, 44, angle)
        shoulder = extend(hip, 52, angle)
        if move == 'hold':
            arm = (shoulder[0], 4)
            wrist = (arm[0] + 28, 4)
        else:
            # Elbows track slightly out of the side plane. Keep the
            # projected forearm nearly upright as the upper arm foreshortens.
            wrist = (125, 2)
            arm = (125 - 7 * t, -26 + t)
    elif move == 'press':
        ankle, knee, hip = (0, 0), (-6, -42), (-50, -42)
        angle = -pi / 2
        shoulder = (-102, -42)
        wrist = (-102 + 20 * t, -100 + 44 * t)
        arm = (wrist[0] + 3 * t, wrist[1] + 27.5)
    else:
        if move in ('pull', 'hinge'):
            depth = 1 - t if move == 'pull' else t
            shin, thigh, lean = ((.36, 1.26, 1.174) if move == 'pull'
                                 else (.09, .66, 1.22))
            shin *= depth
            thigh *= depth
            angle = .05 + (lean - .05) * depth
        else:
            shin = .045 + .56 * t
            thigh = .045 + ({'parallel': 1.525, 'deep': 1.86}.get(move, 1.68)) * t
        knee = extend(ankle, 43, shin)
        hip = extend(knee, 44, -thigh)
        if move in ("squat", "parallel", "deep"):
            angle = asin((7 - hip[0]) / 52)
        shoulder = extend(hip, 52, angle)
        x, y = shoulder
        if move == 'squat' and gear == 'bar':
            # Bar rests just behind the shoulder in the sagittal projection.
            wrist = (x - 6, y - 3)
            arm = (x - 14, y + 23)
        elif move in ('parallel', 'deep'):
            arm, wrist = (x + 31, y), (x + 59, y)
        else:
            grip = 16 if move in ('pull', 'hinge') else x
            reach = sqrt(59**2 - (grip - x)**2)
            wrist = (grip, y + reach)
            arm = (x + (grip - x) * 31 / 59, y + reach * 31 / 59)
    head = extend(shoulder, 21, angle)
    return ankle, knee, hip, shoulder, head, arm, wrist


def generate():
    lines = ["part of 'exercise_motion.dart';", "",
             "const _motions = <String, (String, String)>{"]
    paths = {}
    for slug, (move, gear) in MOVES.items():
        key = move + ('Bar' if move == 'squat' and gear == 'bar' else '')
        lines.append(f"  '{slug}': ('{key}', '{gear}'),")
        paths[key] = (move, gear)
    lines += ['};', '', 'const _poses = <String, List<double>>{']
    for key, (move, gear) in paths.items():
        lines.append(f"  '{key}': [")
        for i in range(1 if move == 'hold' else 41):
            points = pose(move, gear, i / 40)
            lines.append('    ' + ', '.join(f'{v:.2f}' for p in points for v in p) + ',')
        lines.append('  ],')
    return '\n'.join(lines + ['};', ''])
