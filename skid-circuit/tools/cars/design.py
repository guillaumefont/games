"""Skidit's cars, designed from scratch (Guillaume, 2026-12-13: "Try new design from scratch that I want
both simple and carefully designed").

One design language for every car, seen from straight above, nose to the right (+x), metres, car
centre at 0, 0. Each car is a short spec: a plan-view outline (half widths along the length), a
glasshouse, and a few optional pieces (wing, stripes, bonnet scoop). Everything else follows from the
same rules, so the cars read as a family:

- Few shapes, each one deliberate: body, top surface, glasshouse, roof, lamps, wing. No vents, grilles,
  mesh, tread or hairlines.
- Light from above and slightly from the left of the car (the top of the picture): the top surface is a
  lit plane, the sides roll off to dark, the far side darker than the near one.
- Paint is grey around the game shader's reference brightness (shaders/car_paint.gdshader), so every
  paint colour keeps the light; highlights go white.

    python3 tools/cars/design.py [--preview DIR] [car ...]   (from the skid-circuit folder; Playwright)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from draw_cars import render_svgs, tint  # noqa: E402

W_PX, H_PX = 1200, 600


def _catmull(pts, steps=10, closed=False):
    n = len(pts)
    out = []
    rng = range(n) if closed else range(n - 1)
    for i in rng:
        p0 = pts[(i - 1) % n] if closed else pts[max(i - 1, 0)]
        p1, p2 = pts[i], pts[(i + 1) % n]
        p3 = pts[(i + 2) % n] if closed else pts[min(i + 2, n - 1)]
        for k in range(steps):
            t = k / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    if not closed:
        out.append(pts[-1])
    return out


def plan(half):
    """half: [(x, half width)] from the nose back to the tail -> a smooth closed outline, symmetric."""
    side = _catmull(half, 14)
    side = [(x, max(y, 0.0)) for x, y in side]
    return [(x, -y) for x, y in side] + [(x, y) for x, y in reversed(side)]


def d_of(pts):
    return "M" + " L".join(f"{x:.4f},{y:.4f}" for x, y in pts) + " Z"


def scaled(pts, sx, sy, cx=0.0):
    return [(cx + (x - cx) * sx, y * sy) for x, y in pts]


def rrect(x0, x1, hf, hb, rf, rb, bow=0.0):
    """A rounded panel from x1 (front, half width hf) back to x0 (half width hb), corners rf / rb,
    front and back edges bowed out by `bow` (a windscreen's curve)."""
    pts = [(x1 - rf, -hf), (x1 + bow * 0.3, -hf + rf * 0.6), (x1 + bow, 0), (x1 + bow * 0.3, hf - rf * 0.6), (x1 - rf, hf),
           ((x0 + x1) / 2, (hf + hb) / 2 + 0.01), (x0 + rb, hb), (x0 - bow * 0.3, hb - rb * 0.6), (x0 - bow * 0.6, 0),
           (x0 - bow * 0.3, -hb + rb * 0.6), (x0 + rb, -hb), ((x0 + x1) / 2, -(hf + hb) / 2 - 0.01)]
    return _catmull(pts, 10, closed=True)


# ---------------------------------------------------------------------------------------------
# Specs: proportions first. Lengths are real-car-like, widths include the arches.

CARS = {
    # rear-engined GT racer: a narrow rounded nose, front wings swelling over the wheels, a pinched
    # waist at the doors, wide hips, louvred engine cover, big wing
    "dart": dict(
        half=[(2.22, 0.0), (2.21, 0.22), (2.16, 0.42), (2.06, 0.6), (1.88, 0.74), (1.6, 0.82), (1.25, 0.84),
              (0.95, 0.79), (0.55, 0.73), (0.0, 0.76), (-0.55, 0.87), (-1.05, 0.93), (-1.5, 0.93), (-1.88, 0.88),
              (-2.1, 0.76), (-2.2, 0.55), (-2.22, 0.0)],
        glass=[[(0.92, -0.5), (1.0, -0.24), (1.02, 0.0), (1.0, 0.24), (0.92, 0.5), (0.36, 0.55), (0.36, -0.55)]],
        cabin_in=[[(0.8, -0.42), (0.86, -0.08), (0.55, -0.08), (0.5, -0.42)]],
        side_glass=[[(0.3, -0.6), (-0.25, -0.63), (-0.6, -0.62), (-0.2, -0.58)]],
        slots=[[(-0.42, -0.72), (-1.1, -0.83), (-1.05, -0.76), (-0.45, -0.67)]],
        centre_slots=[[(1.62, -0.2), (1.62, 0.2), (1.3, 0.13), (1.3, -0.13)]],
        louvres=[(-0.68, -1.32, 0.12, 0.42, 6), (1.95, 1.72, 0.44, 0.56, 3)],
        mirrors=[[(0.55, -0.72), (0.47, -0.92), (0.38, -0.92), (0.44, -0.72)]],
        trim=[("lamp", "front", 1.8, 0.46, 0.74, 0.03, 0.085), ("tail", "back", -1.6, 0.66, 0.9, 0.02, 0.07)],
        number="27", number_at=(-0.12, 0.0, 0.36, 0.38),
        wing=(-1.86, -2.08, 0.93),
    ),
    # V12 wedge supercar: one sharp line from the pointed nose to a square tail, cab forward,
    # hexagonal engine cover with slats, big side intakes, small lip spoiler
    "wedge": dict(
        tension=0.6,
        half=[(2.34, 0.0), (2.32, 0.2), (2.22, 0.46), (2.0, 0.7), (1.7, 0.84), (1.3, 0.88), (0.9, 0.85), (0.4, 0.86),
              (-0.2, 0.92), (-0.9, 0.98), (-1.6, 0.98), (-2.05, 0.94), (-2.26, 0.86), (-2.32, 0.6), (-2.33, 0.0)],
        glass=[[(0.78, -0.52), (0.98, -0.2), (1.02, 0.0), (0.98, 0.2), (0.78, 0.52), (0.1, 0.58), (0.1, -0.58)]],
        cabin_in=[[(0.66, -0.44), (0.76, -0.1), (0.4, -0.1), (0.34, -0.44)]],
        side_glass=[[(0.05, -0.62), (-0.5, -0.64), (-0.75, -0.6), (-0.4, -0.58)]],
        slots=[[(-0.3, -0.8), (-1.05, -0.94), (-1.15, -0.85), (-0.4, -0.72)],
               [(1.95, -0.3), (2.12, -0.36), (2.08, -0.5), (1.9, -0.5)]],
        centre_slots=[[(-0.55, -0.42), (-0.55, 0.42), (-1.0, 0.5), (-1.75, 0.44), (-1.75, -0.44), (-1.0, -0.5)]],
        paint_pieces=[],
        louvres=[],
        bars=[(-0.7, -1.62, 0.42, 6)],
        mirrors=[[(0.4, -0.84), (0.3, -1.0), (0.2, -1.0), (0.26, -0.84)]],
        trim=[("lamp", "front", 1.9, 0.5, 0.82, 0.03, 0.08), ("tail", "back", -2.1, 0.3, 0.9, 0.02, 0.06),
              ("dark1", "back", -2.22, -1, 0.82, 0.02, 0.06)],
    ),
    # open-top mid-engined hypercar: low screen, two seats in a dark tub behind it, roll hoops,
    # long louvred tail
    "pickup": dict(
        half=[(2.24, 0.0), (2.22, 0.24), (2.14, 0.48), (1.96, 0.7), (1.68, 0.84), (1.3, 0.87), (0.95, 0.8),
              (0.4, 0.78), (-0.3, 0.84), (-0.95, 0.92), (-1.55, 0.92), (-1.95, 0.85), (-2.18, 0.7), (-2.24, 0.4), (-2.25, 0.0)],
        glass=[[(0.86, -0.56), (0.97, -0.25), (0.99, 0.0), (0.97, 0.25), (0.86, 0.56), (0.66, 0.6), (0.66, -0.6)]],
        cockpit=[[(0.64, -0.6), (0.66, 0.0), (0.64, 0.6), (-0.5, 0.58), (-0.6, 0.0), (-0.5, -0.58)]],
        seats=[[(0.42, -0.5), (0.44, -0.1), (-0.34, -0.1), (-0.38, -0.5)]],
        paint_pieces=[[(-0.56, -0.5), (-0.56, -0.16), (-0.8, -0.2), (-0.8, -0.46)],
                      [(-0.56, 0.5), (-0.56, 0.16), (-0.8, 0.2), (-0.8, 0.46)]],
        slots=[[(-0.6, -0.76), (-1.2, -0.85), (-1.15, -0.77), (-0.62, -0.7)]],
        louvres=[(-0.95, -1.75, 0.1, 0.5, 7)],
        centre_slots=[[(1.75, -0.18), (1.75, 0.18), (1.45, 0.12), (1.45, -0.12)]],
        trim=[("lamp", "front", 1.75, 0.5, 0.8, 0.03, 0.08), ("tail", "back", -2.05, 0.2, 0.75, 0.02, 0.06)],
    ),
    # endurance prototype: long and wide, front wheel pods, a teardrop canopy, shark fin to a full-width wing
    "proto": dict(
        half=[(2.3, 0.0), (2.28, 0.3), (2.2, 0.62), (2.0, 0.86), (1.7, 0.95), (1.25, 0.95), (0.9, 0.82),
              (0.5, 0.74), (-0.1, 0.76), (-0.7, 0.9), (-1.3, 0.96), (-1.85, 0.95), (-2.18, 0.86), (-2.28, 0.6), (-2.3, 0.0)],
        glass=[[(1.0, -0.36), (1.12, -0.16), (1.15, 0.0), (1.12, 0.16), (1.0, 0.36), (0.15, 0.42), (-0.25, 0.3),
                (-0.3, 0.0), (-0.25, -0.3), (0.15, -0.42)]],
        cabin_in=[[(0.88, -0.3), (0.95, -0.06), (0.55, -0.06), (0.5, -0.32)]],
        fin=[[(-0.4, -0.025), (-0.4, 0.025), (-2.0, 0.02), (-2.0, -0.02)]],
        slots=[[(0.85, -0.82), (0.3, -0.72), (0.3, -0.64), (0.85, -0.72)],
               [(1.9, -0.48), (2.05, -0.5), (2.02, -0.66), (1.85, -0.62)]],
        louvres=[(1.7, 1.25, 0.66, 0.86, 4), (-0.7, -1.4, 0.2, 0.5, 5)],
        mirrors=[[(0.75, -0.8), (0.68, -0.98), (0.58, -0.98), (0.63, -0.8)]],
        trim=[("lamp", "front", 1.85, 0.62, 0.92, 0.03, 0.08), ("tail", "back", -1.9, 0.7, 0.95, 0.02, 0.06),
              ("dark1", "front", 2.1, -1, 0.5, 0.0, 0.06)],
        number="8", number_at=(1.45, 0.0, 0.3, 0.34),
        wing=(-1.95, -2.2, 0.96),
    ),
    # muscle coupe: long flat bonnet with a scoop, upright glass, short deck, chrome at both ends, stripes
    "muscle": dict(
        tension=0.7,
        half=[(2.3, 0.0), (2.3, 0.5), (2.26, 0.8), (2.1, 0.88), (1.5, 0.9), (0.6, 0.88), (-0.4, 0.88), (-1.4, 0.9),
              (-2.05, 0.9), (-2.26, 0.84), (-2.3, 0.5), (-2.3, 0.0)],
        stripes=[(-0.26, -0.12), (0.12, 0.26)],
        glass=[[(0.45, -0.62), (0.5, 0.0), (0.45, 0.62), (-0.85, 0.6), (-0.9, 0.0), (-0.85, -0.6)]],
        roof=[(0.08, -0.58), (0.1, 0.0), (0.08, 0.58), (-0.55, 0.56), (-0.57, 0.0), (-0.55, -0.56)],
        cabin_in=[[(0.4, -0.5), (0.43, -0.1), (0.2, -0.1), (0.17, -0.5)]],
        paint_pieces=[[(1.45, -0.2), (1.45, 0.2), (1.0, 0.24), (1.0, -0.24)]],
        top_dark=[[(1.45, -0.17), (1.45, 0.17), (1.38, 0.17), (1.38, -0.17)]],
        mirrors=[[(0.45, -0.86), (0.4, -0.98), (0.3, -0.98), (0.33, -0.86)]],
        trim=[("chrome", "front", 2.1, 0.0, 0.9, 0.0, 0.05), ("lamp", "front", 2.1, 0.5, 0.78, 0.06, 0.12),
              ("chrome", "back", -2.1, 0.0, 0.9, 0.0, 0.05), ("tail", "back", -2.1, 0.4, 0.8, 0.06, 0.12)],
    ),
    # V8 roadster: long bonnet between rounded wings, small screen, two seats, short tail, stripes
    "bubble": dict(
        half=[(2.12, 0.0), (2.1, 0.3), (2.0, 0.56), (1.8, 0.74), (1.4, 0.82), (1.0, 0.79), (0.55, 0.7),
              (0.0, 0.72), (-0.6, 0.82), (-1.15, 0.86), (-1.6, 0.82), (-1.95, 0.68), (-2.1, 0.4), (-2.12, 0.0)],
        stripes=[(-0.22, -0.1), (0.1, 0.22)],
        glass=[[(0.36, -0.56), (0.44, -0.25), (0.46, 0.0), (0.44, 0.25), (0.36, 0.56), (0.22, 0.58), (0.22, -0.58)]],
        cockpit=[[(0.2, -0.6), (0.22, 0.0), (0.2, 0.6), (-0.8, 0.6), (-0.9, 0.0), (-0.8, -0.6)]],
        seats=[[(0.0, -0.52), (0.02, -0.08), (-0.66, -0.08), (-0.7, -0.52)]],
        centre_slots=[[(2.0, -0.26), (2.04, 0.0), (2.0, 0.26), (1.9, 0.24), (1.92, 0.0), (1.9, -0.24)]],
        trim=[("lamp", "front", 1.78, 0.44, 0.7, 0.03, 0.09), ("tail", "back", -1.85, 0.42, 0.7, 0.02, 0.06)],
    ),
    # 2010s rally hatch: short and boxy, flared arches, roof scoop, small roof spoiler, light pod
    "r10": dict(
        tension=0.8,
        half=[(1.98, 0.0), (1.97, 0.45), (1.9, 0.72), (1.65, 0.86), (1.1, 0.9), (0.75, 0.82), (-0.6, 0.82),
              (-0.95, 0.9), (-1.5, 0.9), (-1.85, 0.82), (-1.96, 0.55), (-1.98, 0.0)],
        glass=[[(0.62, -0.66), (0.68, 0.0), (0.62, 0.66), (-1.35, 0.64), (-1.4, 0.0), (-1.35, -0.64)]],
        roof=[(0.2, -0.6), (0.22, 0.0), (0.2, 0.6), (-1.15, 0.58), (-1.18, 0.0), (-1.15, -0.58)],
        cabin_in=[[(0.56, -0.54), (0.6, -0.1), (0.36, -0.1), (0.33, -0.54)]],
        roof_pieces=[[(0.1, -0.12), (0.1, 0.12), (-0.25, 0.14), (-0.25, -0.14)]],
        top_dark=[[(0.1, -0.1), (0.1, 0.1), (0.04, 0.1), (0.04, -0.1)]],
        centre_slots=[[(1.6, -0.24), (1.6, 0.24), (1.35, 0.2), (1.35, -0.2)]],
        mirrors=[[(0.6, -0.8), (0.55, -0.97), (0.45, -0.97), (0.48, -0.8)]],
        trim=[("lamp", "front", 1.7, 0.5, 0.82, 0.03, 0.09), ("dark1", "front", 1.85, -1, 0.45, 0.0, 0.07),
              ("tail", "back", -1.75, 0.55, 0.85, 0.02, 0.07)],
        number="12", number_at=(-0.65, 0.0, 0.42, 0.38),
        wing=(-1.62, -1.78, 0.78),
    ),
    # 2020 rally car: the same box pulled wider and lower, big arches, bonnet vents, big wing
    "r20": dict(
        tension=0.8,
        half=[(2.02, 0.0), (2.01, 0.46), (1.93, 0.76), (1.66, 0.94), (1.05, 0.96), (0.7, 0.84), (-0.55, 0.84),
              (-0.9, 0.97), (-1.55, 0.97), (-1.9, 0.86), (-2.0, 0.55), (-2.02, 0.0)],
        glass=[[(0.62, -0.66), (0.68, 0.0), (0.62, 0.66), (-1.3, 0.64), (-1.35, 0.0), (-1.3, -0.64)]],
        roof=[(0.2, -0.6), (0.22, 0.0), (0.2, 0.6), (-1.1, 0.58), (-1.13, 0.0), (-1.1, -0.58)],
        cabin_in=[[(0.56, -0.54), (0.6, -0.1), (0.36, -0.1), (0.33, -0.54)]],
        roof_pieces=[[(0.1, -0.13), (0.1, 0.13), (-0.25, 0.15), (-0.25, -0.15)]],
        top_dark=[[(0.1, -0.11), (0.1, 0.11), (0.04, 0.11), (0.04, -0.11)]],
        louvres=[(1.62, 1.12, 0.22, 0.48, 5)],
        slots=[[(1.6, -0.82), (1.1, -0.86), (1.1, -0.8), (1.6, -0.76)]],
        mirrors=[[(0.6, -0.82), (0.55, -0.99), (0.45, -0.99), (0.48, -0.82)]],
        trim=[("lamp", "front", 1.72, 0.5, 0.86, 0.03, 0.09), ("dark1", "front", 1.88, -1, 0.5, 0.0, 0.08),
              ("tail", "back", -1.78, 0.55, 0.88, 0.02, 0.07)],
        number="7", number_at=(-0.62, 0.0, 0.34, 0.38),
        wing=(-1.72, -1.98, 0.97),
    ),
    # Ice cars (Guillaume, 2026-12-15: dedicated cars for the ice tracks). Studded four-wheel-drive
    # winter racers: a light pod for the dark of the north, snow flaps behind the wheels.
    # Frost: a short studded hatch, rounder than the rally box, a four-lamp pod on the roof's front edge
    "frost": dict(
        tension=0.8,
        half=[(1.92, 0.0), (1.9, 0.34), (1.8, 0.6), (1.58, 0.8), (1.12, 0.86), (0.72, 0.8), (-0.6, 0.8),
              (-0.98, 0.86), (-1.45, 0.86), (-1.74, 0.76), (-1.88, 0.5), (-1.9, 0.0)],
        glass=[[(0.6, -0.64), (0.66, 0.0), (0.6, 0.64), (-1.3, 0.62), (-1.35, 0.0), (-1.3, -0.62)]],
        roof=[(0.16, -0.58), (0.18, 0.0), (0.16, 0.58), (-1.12, 0.56), (-1.15, 0.0), (-1.12, -0.56)],
        cabin_in=[[(0.54, -0.52), (0.58, -0.1), (0.34, -0.1), (0.31, -0.52)]],
        roof_lights=(0.06, 0.46, 4),
        roof_col="#f1f1ec",
        centre_slots=[[(1.55, -0.26), (1.55, 0.26), (1.36, 0.22), (1.36, -0.22)]],
        mirrors=[[(0.58, -0.78), (0.53, -0.95), (0.43, -0.95), (0.46, -0.78)]],
        flaps=[(0.95, 0.74), (-1.62, 0.74)],
        trim=[("lamp", "front", 1.62, 0.48, 0.8, 0.03, 0.09), ("dark1", "front", 1.78, -1, 0.42, 0.0, 0.07),
              ("tail", "back", -1.68, 0.52, 0.82, 0.02, 0.07)],
        number="3", number_at=(-0.62, 0.0, 0.36, 0.36),
    ),
    # Fjord: a long three-box saloon, bonnet and boot clearly apart, a light pod on the bonnet's nose,
    # bonnet louvres and a lip on the boot
    "fjord": dict(
        tension=0.75,
        half=[(2.35, 0.0), (2.34, 0.4), (2.26, 0.72), (2.02, 0.86), (1.35, 0.88), (0.95, 0.83), (-0.9, 0.83),
              (-1.3, 0.88), (-2.0, 0.86), (-2.28, 0.72), (-2.34, 0.4), (-2.35, 0.0)],
        glass=[[(0.86, -0.66), (0.93, 0.0), (0.86, 0.66), (-0.95, 0.64), (-1.0, 0.0), (-0.95, -0.64)]],
        roof=[(0.38, -0.6), (0.4, 0.0), (0.38, 0.6), (-0.62, 0.6), (-0.64, 0.0), (-0.62, -0.6)],
        cabin_in=[[(0.78, -0.54), (0.83, -0.1), (0.56, -0.1), (0.52, -0.54)]],
        roof_lights=(2.0, 0.5, 4),
        roof_col="#f1f1ec",
        louvres=[(1.62, 1.2, 0.18, 0.46, 5)],
        mirrors=[[(0.82, -0.8), (0.77, -0.97), (0.67, -0.97), (0.7, -0.8)]],
        flaps=[(1.1, 0.76), (-1.55, 0.76)],
        trim=[("lamp", "front", 2.08, 0.5, 0.84, 0.03, 0.09), ("tail", "back", -2.12, 0.46, 0.86, 0.02, 0.07)],
        number="21", number_at=(-0.12, 0.0, 0.4, 0.34),
        wing=(-2.02, -2.16, 0.78),
    ),
    # Aurora: a wide, low ice racer on a short body, arches swollen far out over the studded tyres,
    # roof scoop, louvred bonnet, a tall wing across the whole tail
    "aurora": dict(
        tension=0.8,
        half=[(2.1, 0.0), (2.09, 0.45), (2.0, 0.8), (1.76, 0.99), (1.16, 1.01), (0.8, 0.86), (-0.55, 0.86),
              (-0.92, 1.03), (-1.6, 1.03), (-1.95, 0.93), (-2.08, 0.6), (-2.1, 0.0)],
        glass=[[(0.56, -0.62), (0.63, 0.0), (0.56, 0.62), (-1.1, 0.6), (-1.15, 0.0), (-1.1, -0.6)]],
        roof=[(0.15, -0.56), (0.17, 0.0), (0.15, 0.56), (-0.95, 0.55), (-0.98, 0.0), (-0.95, -0.55)],
        cabin_in=[[(0.5, -0.5), (0.54, -0.1), (0.3, -0.1), (0.27, -0.5)]],
        roof_col="#f1f1ec",
        top_dark=[[(0.0, -0.12), (0.0, 0.12), (-0.3, 0.14), (-0.3, -0.14)]],
        louvres=[(1.66, 1.12, 0.2, 0.5, 5)],
        slots=[[(1.7, -0.92), (1.2, -0.95), (1.2, -0.88), (1.7, -0.85)], [(-0.95, -0.95), (-1.5, -0.97), (-1.5, -0.9), (-0.95, -0.88)]],
        mirrors=[[(0.55, -0.84), (0.5, -1.0), (0.4, -1.0), (0.43, -0.84)]],
        flaps=[(0.84, 0.86), (-1.7, 0.9)],
        trim=[("lamp", "front", 1.8, 0.5, 0.9, 0.03, 0.09), ("dark1", "front", 1.95, -1, 0.55, 0.0, 0.08),
              ("tail", "back", -1.85, 0.55, 0.92, 0.02, 0.07)],
        number="1", number_at=(-0.62, 0.0, 0.32, 0.36),
        wing=(-1.8, -2.08, 1.03),
    ),
}


# ---------------------------------------------------------------------------------------------
# Drawing


class Svg:
    def __init__(self):
        self.defs, self.items = [], []

    def add(self, kind, s):
        self.items.append((kind, s))

    def doc(self, mode, scale=1):
        w, h = int(W_PX * scale), int(H_PX * scale)
        out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="-2.5 -1.25 5 2.5">',
               "<defs>" + "".join(self.defs) + "</defs>"]
        for kind, s in self.items:
            if mode == "color":
                out.append(s)
            elif mode == "mask":
                out.append(_solid(s, "#fff" if kind == "paint" else "#000", kind))
        out.append("</svg>")
        return "\n".join(out)


def _solid(s, col, kind):
    import re
    if kind == "light":  # light and shade over paint stay out of the mask
        return ""
    s = re.sub(r'fill="(?!none)[^"]*"', f'fill="{col}"', s)
    s = re.sub(r'stroke="(?!none)[^"]*"', f'stroke="{col}"', s)
    s = re.sub(r'(fill-)?opacity="[^"]*"', "", s)
    s = re.sub(r'filter="[^"]*"', "", s)
    return s


def grey(v):
    k = max(0, min(255, int(round(v * 255))))
    return f"#{k:02x}{k:02x}{k:02x}"


def strip(body, keep, d0, d1):
    """A band following the outline, between d0 and d1 metres in from the edge, over the outline
    points where keep(x, y) is true (one run): a lamp set into a corner, a splitter, a tail light."""
    n = len(body)
    idx = [i for i, p in enumerate(body) if keep(*p)]
    if len(idx) < 2:
        return []
    # one contiguous run (the outline is a loop)
    run = [idx[0]]
    for i in idx[1:]:
        if i == run[-1] + 1:
            run.append(i)
    if len(run) < len(idx):  # wrapped round the loop's start
        start = next(i for k, i in enumerate(idx) if k > 0 and i != idx[k - 1] + 1)
        run = [i for i in idx if i >= start] + [i for i in idx if i < start]
    pts = [body[i] for i in run]
    cx = sum(p[0] for p in body) / n

    def off(d):
        out = []
        for k, (x, y) in enumerate(pts):
            a, b = pts[max(k - 1, 0)], pts[min(k + 1, len(pts) - 1)]
            tx, ty = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(tx, ty) or 1
            nx, ny = -ty / ln, tx / ln
            if nx * (cx - x) + ny * (0 - y) < 0:
                nx, ny = -nx, -ny
            out.append((x + nx * d, y + ny * d))
        return out
    return off(d0) + list(reversed(off(d1)))


def louvres(x0, x1, y0, y1, n, slant=0.04):
    """n slanted slats from x0 to x1 (front to back), spanning y0..y1."""
    out = []
    step = (x1 - x0) / n
    for k in range(n):
        a = x0 + k * step
        w = step * 0.38
        out.append([(a, y0), (a + w, y0), (a + w - slant, y1), (a - slant, y1)])
    return out


GLASS = "#273041"      # glass: one dark slate, flat
GLASS_IN = "#323d52"   # what shows through it (seats, dash): barely lighter
SLOT = "#1c1f24"       # vents, slits, intakes, wing: near black
LAMP = "#eef2f4"
TAIL = "#c8231c"


def shape(pts, r=0.02, closed=True):
    """A polygon with softly rounded corners (a stroke of the same colour rounds them)."""
    return d_of(pts) if closed else "M" + " L".join(f"{x:.4f},{y:.4f}" for x, y in pts)


def mirror_y(pts):
    return [(x, -y) for x, y in pts]


def draw(cid):
    sp = CARS[cid]
    g = Svg()
    body = plan(sp["half"])
    bd = d_of(body)
    g.defs.append(f'<clipPath id="body"><path d="{bd}"/></clipPath>')
    g.defs.append('<filter id="b1" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="0.03"/></filter>')
    g.defs.append('<filter id="b2" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="0.09"/></filter>')
    clip = 'clip-path="url(#body)"'

    def poly(kind, pts, fill, r=0.025, extra=""):
        g.add(kind, f'<path d="{d_of(pts)}" fill="{fill}" stroke="{fill}" stroke-width="{r:.3f}" stroke-linejoin="round" {extra}/>')

    def both(kind, pts, fill, r=0.025, extra=""):
        poly(kind, pts, fill, r, extra)
        poly(kind, mirror_y(pts), fill, r, extra)

    # body: one flat paint; the only shading is a soft, single-tone falloff towards the edges
    g.add("paint", f'<path d="{bd}" fill="{grey(0.72)}"/>')
    g.add("light", f'<g {clip}><path d="{bd}" fill="none" stroke="#000" stroke-opacity="0.16" stroke-width="0.3" filter="url(#b2)"/></g>')
    g.add("light", f'<g {clip}><path d="{bd}" fill="none" stroke="#000" stroke-opacity="0.18" stroke-width="0.06" filter="url(#b1)"/></g>')

    # snow flaps hang behind the wheels, just past the body's side (drawn first: the body covers
    # their top edge)
    for fx, fy in sp.get("flaps", []):
        both("part", [(fx, -fy + 0.1), (fx, -fy - 0.08), (fx - 0.06, -fy - 0.08), (fx - 0.06, -fy + 0.1)], SLOT, 0.03)

    # mirrors stand off the doors (drawn first: the body's edge covers their stalk)
    for m in sp.get("mirrors", []):
        both("part", m, SLOT, 0.03)

    for pts in sp.get("slots", []):
        both("part", pts, SLOT, 0.02)
    for pts in sp.get("centre_slots", []):
        poly("part", pts, SLOT, 0.02)

    for y0, y1 in sp.get("stripes", []):
        g.add("part", f'<rect x="-3" y="{y0:.3f}" width="6" height="{y1 - y0:.3f}" fill="#f1f1ec" {clip}/>')
    for pts in sp.get("paint_pieces", []):  # body-coloured parts standing on the body (a scoop, a hoop)
        poly("paint", pts, grey(0.78), 0.03)
        g.add("light", f'<path d="{d_of(pts)}" fill="none" stroke="#000" stroke-opacity="0.25" stroke-width="0.025" filter="url(#b1)"/>')
    for pts in sp.get("cockpit", []):
        poly("part", pts, SLOT, 0.05)
    for pts in sp.get("seats", []):
        both("part", pts, "#2c3036", 0.06)

    # glass: windscreen, side windows, rear glass, flat and dark, the cabin faintly showing through
    for pts in sp.get("glass", []):
        poly("part", pts, GLASS, 0.04)
    for pts in sp.get("side_glass", []):
        both("part", pts, GLASS, 0.03)
    for pts in sp.get("cabin_in", []):
        both("part", pts, GLASS_IN, 0.04)
    if sp.get("roof") and sp.get("roof_col"):
        # a roof in a fixed colour (the ice cars' white roof): not paint
        poly("part", sp["roof"], sp["roof_col"], 0.05)
        g.add("light", f'<path d="{d_of(sp["roof"])}" fill="none" stroke="#000" stroke-opacity="0.2" stroke-width="0.03" filter="url(#b1)"/>')
    elif sp.get("roof"):
        poly("paint", sp["roof"], grey(0.78), 0.05)
        g.add("light", f'<path d="{d_of(sp["roof"])}" fill="none" stroke="#000" stroke-opacity="0.2" stroke-width="0.03" filter="url(#b1)"/>')
        g.defs.append(f'<clipPath id="roof"><path d="{d_of(sp["roof"])}"/></clipPath>')
        for y0, y1 in sp.get("stripes", []):
            g.add("part", f'<rect x="-3" y="{y0:.3f}" width="6" height="{y1 - y0:.3f}" fill="#f1f1ec" clip-path="url(#roof)"/>')
    for pts in sp.get("roof_pieces", []):
        poly("paint", pts, grey(0.8), 0.03)
        g.add("light", f'<path d="{d_of(pts)}" fill="none" stroke="#000" stroke-opacity="0.3" stroke-width="0.025" filter="url(#b1)"/>')
    if sp.get("roof_lights"):
        # a light pod: a dark bar carrying n round lamps
        lx, lhw, ln = sp["roof_lights"]
        g.add("light", f'<rect x="{lx - 0.09:.3f}" y="{-lhw + 0.02:.3f}" width="0.18" height="{2 * lhw:.3f}" rx="0.06" fill="#000" opacity="0.3" filter="url(#b1)"/>')
        g.add("part", f'<rect x="{lx - 0.08:.3f}" y="{-lhw:.3f}" width="0.16" height="{2 * lhw:.3f}" rx="0.06" fill="{SLOT}"/>')
        for k in range(ln):
            y = -lhw + (2 * lhw) * (k + 0.5) / ln
            g.add("part", f'<circle cx="{lx + 0.015:.3f}" cy="{y:.3f}" r="{min(0.065, lhw / ln * 0.75):.3f}" fill="{LAMP}"/>')
    for x0, x1, hw, n in sp.get("bars", []):  # slats across an engine cover
        for k in range(n):
            x = x0 + (x1 - x0) * (k + 0.5) / n
            g.add("part", f'<rect x="{x - 0.025:.3f}" y="{-hw:.3f}" width="0.05" height="{2 * hw:.3f}" rx="0.02" fill="#3a3e45"/>')
    for pts in sp.get("rear_glass", []):
        poly("part", pts, GLASS, 0.03)
        if sp.get("cage"):
            xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
            x0, x1, y0, y1 = min(xs) + 0.05, max(xs) - 0.05, min(ys) + 0.06, max(ys) - 0.06
            g.add("part", f'<path d="M{x0:.3f},{y0:.3f} L{x1:.3f},{y1:.3f} M{x0:.3f},{y1:.3f} L{x1:.3f},{y0:.3f}" stroke="{GLASS_IN}" stroke-width="0.035" stroke-linecap="round"/>')

    # lamps: slim light strips set into the nose corners; tail lamps: thin red strips
    for kind, end, xa, ya, yb, d0, d1 in sp.get("trim", []):
        # (kind, "front"|"back", x past which, |y| from, |y| to, metres in from the edge)
        keep = (lambda xa, ya, yb: (lambda x, y: x > xa and ya <= -y <= yb))(xa, ya, yb) if end == "front" else \
               (lambda xa, ya, yb: (lambda x, y: x < xa and ya <= -y <= yb))(xa, ya, yb)
        if kind == "lamp":
            both("part", strip(body, keep, d0, d1), SLOT, 0.025)
            both("part", strip(body, keep, d0 + 0.012, d1 - 0.012), LAMP, 0.008)
        elif kind == "tail":
            both("part", strip(body, keep, d0, d1), TAIL, 0.01)
        elif kind == "chrome":
            both("part", strip(body, keep, d0, d1), "#b8bdc3", 0.01)
        elif kind == "dark":
            both("part", strip(body, keep, d0, d1), SLOT, 0.01)
        elif kind == "dark1":  # across the middle: one piece, not mirrored
            poly("part", strip(body, keep, d0, d1), SLOT, 0.01)
    for xs in sp.get("louvres", []):
        for pts in louvres(*xs):
            both("part", pts, SLOT, 0.012)

    for pts in sp.get("fin", []):
        poly("part", pts, SLOT, 0.02)
    for pts in sp.get("top_dark", []):  # dark pieces over the glass (a roof scoop's mouth)
        poly("part", pts, SLOT, 0.02)

    # number panel
    if sp.get("number"):
        x, y, w, h = sp["number_at"]
        g.add("part", f'<rect x="{x - w / 2:.3f}" y="{y - h / 2:.3f}" width="{w:.3f}" height="{h:.3f}" rx="0.05" fill="#f6f6f2"/>')
        g.add("part", f'<text x="{x:.3f}" y="{y:.3f}" font-family="DejaVu Sans" font-weight="bold" '
                      f'font-style="italic" font-size="{h * 0.7:.3f}" text-anchor="middle" dominant-baseline="central" fill="#15171a">{sp["number"]}</text>')

    # wing: a black blade, end plates in a light metal
    if sp.get("wing"):
        wx0, wx1, whw = sp["wing"]
        g.add("light", f'<rect x="{wx1 + 0.05:.3f}" y="{-whw + 0.02:.3f}" width="{wx0 - wx1:.3f}" height="{2 * whw:.3f}" rx="0.03" fill="#000" opacity="0.35" filter="url(#b1)"/>')
        g.add("part", f'<rect x="{wx1:.3f}" y="{-whw:.3f}" width="{wx0 - wx1:.3f}" height="{2 * whw:.3f}" rx="0.03" fill="{SLOT}"/>')
        for sg in (-1, 1):
            g.add("paint", f'<rect x="{wx1 - 0.03:.3f}" y="{sg * whw - 0.03:.3f}" width="{wx0 - wx1 + 0.06:.3f}" height="0.06" rx="0.02" fill="{grey(0.66)}"/>')
    return g


OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "cars")

if __name__ == "__main__":
    # python3 tools/cars/design.py [car ...]               -> cars/<id>.png, <id>_show.png, <id>_mask.png
    # python3 tools/cars/design.py --preview DIR [car ...] -> also a large orange version in DIR
    args = sys.argv[1:]
    preview = None
    if "--preview" in args:
        i = args.index("--preview"); preview = args[i + 1]; del args[i:i + 2]
    ids = args or list(CARS)
    jobs = []
    for cid in ids:
        g = draw(cid)
        for name in ("", "_show"):  # the same art in races and menus
            jobs.append((g.doc("color"), os.path.join(OUT, f"{cid}{name}.png"), W_PX, H_PX))
        jobs.append((g.doc("mask"), os.path.join(OUT, f"{cid}_mask.png"), W_PX, H_PX))
        if preview:
            os.makedirs(preview, exist_ok=True)
            jobs.append((g.doc("color", 2), os.path.join(preview, f"{cid}_big.png"), W_PX * 2, H_PX * 2))
            jobs.append((g.doc("mask", 2), os.path.join(preview, f"{cid}_big_mask.png"), W_PX * 2, H_PX * 2))
    render_svgs(jobs)
    if preview:
        for cid in ids:
            tint(os.path.join(preview, f"{cid}_big.png"), os.path.join(preview, f"{cid}_big_mask.png"),
                 os.path.join(preview, f"{cid}_orange.png"))
    print("drew", ", ".join(ids))
