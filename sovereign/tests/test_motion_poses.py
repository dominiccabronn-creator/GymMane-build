"""Run from the builder root with python -m unittest sovereign.tests.test_motion_poses."""
import math
import unittest

from sovereign.motion_poses import MOVES, pose


class MotionTest(unittest.TestCase):
    def test_support_and_segment_lengths(self):
        for move, gear in MOVES.values():
            first = pose(move, gear, 0)
            for i in range(101):
                points = pose(move, gear, i / 100)
                ankle, knee, hip, shoulder, head, elbow, hand = points
                self.assertEqual(ankle, first[0])
                for a, b, length in zip(points, points[1:], (43, 44, 52, 21)):
                    self.assertAlmostEqual(math.dist(a, b), length, delta=.6)
                if move in ('push', 'hold'):
                    self.assertEqual(hand, first[-1])
                    self.assertAlmostEqual(math.dist(ankle, shoulder), 139)
                if move == 'hold':
                    self.assertEqual(points, first)
                if move == 'press':
                    self.assertEqual(points[:5], first[:5])
                if gear == 'bar' and move != 'press':
                    self.assertAlmostEqual(hand[0], first[-1][0])
                if move in ('pull', 'hinge'):
                    self.assertAlmostEqual(math.dist(shoulder, hand), 59)

    def test_bar_starts_at_floor_and_finishes_at_lockout(self):
        start = pose('pull', 'bar', 0)
        self.assertAlmostEqual(start[-1][1] + 23, 8, delta=.1)
        finish = pose('pull', 'bar', 1)
        self.assertEqual(finish[2], (0, -87))
        self.assertLess(finish[-1][1], start[-1][1])
