from __future__ import annotations

import math

import bpy
from mathutils import Matrix, Vector

from geometria import (
    Materials,
    Point,
    Point2,
    Shape,
    airfoil,
    build_mesh,
    ellipsoid,
    extrude,
    intake_rings,
    lathe,
    loft,
    merge,
    place_mesh,
    rod,
    round_corners,
    sample_row,
    side_angle,
    side_plate,
    smooth_path,
    smooth_rows,
    subtract,
    superellipse,
    text_shape,
    transform,
    tube,
    with_mirror,
)

BODY = "carroceria"
WHITE = "detalle_blanco"
CARBON = "fibra_carbono"
TIRE = "neumatico"
TIRE_BAND = "banda_neumatico"
METAL = "llanta"
HELMET = "casco"
VISOR = "visor"
DARK = "interior"
SUIT = "traje"
LIGHT = "luz_trasera"

CAR_ROOT_NAME = "AutoF1"
BODY_SIDES = 40
FRONT_AXLE_X = 1.70
REAR_AXLE_X = -1.75
WHEEL_RADIUS = 0.36
FRONT_WHEEL_WIDTH = 0.31
REAR_WHEEL_WIDTH = 0.40
CAR_HALF_WIDTH = 1.0

MONOCOQUE_ROWS = (
    (2.92, 0.055, 0.115, 0.175, 2.2),
    (2.82, 0.092, 0.105, 0.225, 2.4),
    (2.50, 0.125, 0.125, 0.335, 2.6),
    (2.10, 0.155, 0.170, 0.450, 2.8),
    (1.70, 0.185, 0.190, 0.550, 3.0),
    (1.30, 0.225, 0.170, 0.620, 3.0),
    (0.95, 0.270, 0.130, 0.655, 3.0),
    (0.60, 0.320, 0.100, 0.665, 3.2),
    (0.10, 0.350, 0.090, 0.665, 3.2),
    (-0.40, 0.330, 0.090, 0.640, 3.0),
    (-1.00, 0.250, 0.100, 0.540, 2.8),
    (-1.60, 0.160, 0.130, 0.430, 2.6),
    (-2.10, 0.100, 0.180, 0.360, 2.4),
    (-2.35, 0.060, 0.220, 0.320, 2.2),
)
ENGINE_COVER_ROWS = (
    (-0.16, 0.115, 0.640, 0.965, 2.3, 0.10),
    (-0.30, 0.135, 0.500, 0.985, 2.3, 0.25),
    (-0.60, 0.150, 0.400, 0.965, 2.2, 0.60),
    (-1.00, 0.140, 0.350, 0.880, 2.1, 0.70),
    (-1.50, 0.110, 0.300, 0.720, 2.0, 0.60),
    (-2.00, 0.070, 0.280, 0.540, 2.0, 0.40),
    (-2.20, 0.045, 0.280, 0.440, 2.0, 0.20),
)
SIDEPOD_ROWS = (
    (0.56, 0.345, 0.68, 0.350, 0.605, 3.2, 0.10),
    (0.46, 0.31, 0.725, 0.305, 0.628, 3.2, 0.25),
    (0.15, 0.24, 0.765, 0.230, 0.625, 3.0, 0.38),
    (-0.35, 0.18, 0.755, 0.150, 0.585, 2.8, 0.30),
    (-0.85, 0.12, 0.62, 0.110, 0.500, 2.6, 0.12),
    (-1.35, 0.06, 0.42, 0.100, 0.410, 2.5, 0.05),
    (-1.90, 0.02, 0.24, 0.120, 0.340, 2.4, 0.00),
)
SIDEPOD_BAND_START_X = -0.40
SIDEPOD_BAND_END_X = -0.62
COCKPIT_CENTER_X = 0.30
COCKPIT_HALF_LENGTH = 0.42
COCKPIT_HALF_WIDTH = 0.225


def cockpit_outline(samples: int) -> list[Point2]:
    outline = []
    for sample in range(samples):
        angle = 2 * math.pi * sample / samples
        taper = 1 - 0.22 * math.cos(angle)
        outline.append((
            COCKPIT_CENTER_X + COCKPIT_HALF_LENGTH * math.cos(angle),
            COCKPIT_HALF_WIDTH * math.sin(angle) * taper,
        ))
    return outline


def monocoque_top(x: float, y: float) -> float:
    _key, half_width, low, high, exponent = sample_row(MONOCOQUE_ROWS, x)
    drop = (1 - min(abs(y) / half_width, 1.0) ** exponent) ** (1 / exponent)
    return (low + high) / 2 + (high - low) / 2 * drop


def monocoque(materials: Materials) -> Shape:
    rows = smooth_rows(MONOCOQUE_ROWS, 5)
    rings = [[(x, y, z) for y, z in superellipse(*section, BODY_SIDES)] for x, *section in rows]

    def livery(span: int, side: int) -> str:
        x = rows[span][0]
        angle = side_angle(side, BODY_SIDES)
        if 205 < angle < 335:
            return CARBON
        if x > 2.6 or (x > 0.75 and abs(angle - 90) < 19):
            return WHITE
        return BODY

    outline = cockpit_outline(48)
    cutter = loft([[(x, y, z) for x, y in outline] for z in (0.30, 1.10)], DARK)
    return subtract(loft(rings, livery), cutter, materials)


def cockpit_details() -> Shape:
    rim = [Vector((x, y, monocoque_top(x, y) + 0.004)) for x, y in cockpit_outline(48)]
    headrest = ellipsoid((-0.05, 0.0, 0.62), (0.09, 0.19, 0.12), 10, 20, DARK)
    steering = [
        rod((0.50, -0.11, 0.585), (0.50, 0.11, 0.585), 0.03, 0.075, DARK),
        rod((0.50, 0.0, 0.585), (0.72, 0.0, 0.52), 0.04, 0.04, CARBON),
    ]
    return merge((tube(rim, 0.017, CARBON, closed=True, sides=8), headrest, *steering))


def driver() -> Shape:
    rings, sides = 22, 36

    def helmet_paint(span: int, side: int) -> str:
        level = 180 * (span + 1) / rings - 90
        azimuth = side_angle(side, sides)
        facing = min(azimuth, 360 - azimuth)
        if -12 < level < 26 and facing < 80:
            return VISOR
        if level > 58 or (26 <= level < 38 and facing < 80):
            return BODY
        return HELMET

    helmet = ellipsoid((0.13, 0.0, 0.715), (0.145, 0.118, 0.135), rings, sides, helmet_paint)
    torso = ellipsoid((0.12, 0.0, 0.46), (0.17, 0.20, 0.17), 10, 20, SUIT)
    return merge((helmet, torso))


def halo() -> Shape:
    half = ((-0.13, 0.245, 0.64), (-0.04, 0.262, 0.77), (0.18, 0.268, 0.852), (0.44, 0.215, 0.875), (0.61, 0.115, 0.872))
    hoop = (*half, (0.665, 0.0, 0.870), *((x, -y, z) for x, y, z in reversed(half)))
    pillar = smooth_path(((0.675, 0.0, 0.858), (0.76, 0.0, 0.79), (0.86, 0.0, 0.64)), 5)
    return merge((
        tube(smooth_path(hoop, 5), 0.026, CARBON, sides=12),
        tube(pillar, 0.020, CARBON, sides=10),
    ))


def engine_cover() -> Shape:
    rows = smooth_rows(ENGINE_COVER_ROWS, 5)
    rings = []
    for x, half_width, low, high, exponent, flare in rows:
        section = superellipse(half_width, low, high, exponent, BODY_SIDES)
        rings.append([(x, y * (1 + flare * (high - z) / (high - low)), z) for y, z in section])
    intake = intake_rings(rings[0], 0.16, 0.82)

    def livery(span: int, side: int) -> str:
        if span == 0:
            return DARK
        return WHITE if span > 1 and abs(side_angle(side, BODY_SIDES) - 90) < 28 else BODY

    fin = side_plate(
        round_corners(((-0.75, 0.92), (-1.35, 0.90), (-2.02, 0.80), (-2.02, 0.46), (-0.75, 0.70)), 0.06),
        0.0,
        0.012,
        WHITE,
    )
    camera = merge((
        rod((-0.32, -0.085, 1.025), (-0.32, 0.085, 1.025), 0.075, 0.035, CARBON, sides=14),
        rod((-0.32, 0.0, 0.96), (-0.32, 0.0, 1.02), 0.05, 0.02, CARBON),
    ))
    exhaust = tube([Vector((-2.05, 0.0, 0.375)), Vector((-2.34, 0.0, 0.395))], 0.036, METAL, sides=18)
    return merge((loft([*intake, *rings], livery, caps=(DARK, BODY)), fin, camera, exhaust))


def sidepods() -> Shape:
    rows = smooth_rows(SIDEPOD_ROWS, 6)
    rings = []
    for x, inner, outer, low, high, exponent, undercut in rows:
        center, half_width = (inner + outer) / 2, (outer - inner) / 2
        middle, half_height = (low + high) / 2, (high - low) / 2
        ring = []
        for y, z in superellipse(half_width, low, high, exponent, BODY_SIDES):
            depth = max((middle - z) / half_height, 0.0)
            tuck = undercut * 2 * half_width * depth**1.4 if y > 0 else 0.0
            ring.append((x, center + y - tuck, z))
        rings.append(ring)
    intake = intake_rings(rings[0], 0.18, 0.84)

    def livery(span: int, side: int) -> str:
        if span == 0:
            return DARK
        angle = side_angle(side, BODY_SIDES)
        if 215 < angle < 345:
            return CARBON
        x = rows[max(span - 2, 0)][0]
        return WHITE if SIDEPOD_BAND_END_X < x < SIDEPOD_BAND_START_X else BODY

    return with_mirror(loft([*intake, *rings], livery, caps=(DARK, BODY)))


def mirrors() -> Shape:
    def housing(_span: int, side: int) -> str:
        return METAL if 135 < side_angle(side, 20) < 225 else BODY

    return with_mirror(merge((
        ellipsoid((0.60, 0.50, 0.715), (0.040, 0.088, 0.036), 12, 20, housing),
        rod((0.60, 0.47, 0.70), (0.52, 0.29, 0.60), 0.035, 0.010, CARBON),
        rod((0.60, 0.53, 0.70), (0.44, 0.56, 0.60), 0.035, 0.010, CARBON),
    )))


def floor() -> Shape:
    half = ((1.00, 0.20), (0.80, 0.52), (0.60, 0.75), (0.30, 0.81), (-0.95, 0.81), (-1.18, 0.70), (-1.30, 0.49), (-1.75, 0.48))
    outline = round_corners((*half, *((x, -y) for x, y in reversed(half))), 0.08)
    plank = extrude([(x, y, 0.055) for x, y in outline], (0.0, 0.0, 0.024), CARBON)
    edge = round_corners(((0.22, 0.825), (0.16, 0.875), (-0.78, 0.875), (-0.88, 0.825)), 0.03)
    edge_wing = extrude([(x, y, 0.095) for x, y in edge], (0.0, 0.0, 0.010), CARBON)
    fence_outline = round_corners(((1.02, 0.06), (0.95, 0.24), (0.62, 0.29), (0.55, 0.06)), 0.05)
    fences = [
        transform(
            side_plate(fence_outline, 0.0, 0.010, CARBON),
            Matrix.Translation((0.0, offset, 0.0)) @ Matrix.Rotation(math.radians(-turn), 4, "Z"),
        )
        for offset, turn in ((0.44, 9.0), (0.56, 14.0), (0.70, 20.0))
    ]
    return merge((plank, with_mirror(merge((edge_wing, *fences)))))


def diffuser() -> Shape:
    roof = ((-1.70, 0.060), (-1.95, 0.090), (-2.20, 0.165), (-2.40, 0.270))
    panel = loft(
        [[(x, -0.48, z), (x, 0.48, z), (x, 0.48, z + 0.018), (x, -0.48, z + 0.018)] for x, z in roof],
        CARBON,
    )
    wall = ((-1.70, 0.045), (-2.40, 0.075), (-2.40, 0.285), *reversed(roof[1:3]))
    strakes = [side_plate(wall, y, 0.010, CARBON) for y in (0.16, 0.32, 0.48)]
    lamp = extrude(
        [(-2.372, -0.035, 0.225), (-2.372, 0.035, 0.225), (-2.372, 0.035, 0.325), (-2.372, -0.035, 0.325)],
        (0.03, 0.0, 0.0),
        LIGHT,
    )
    return merge((panel, with_mirror(merge(strakes)), lamp))


def front_wing_element(index: int) -> Shape:
    span, stations = 0.93, 24
    rings = []
    for station in range(stations + 1):
        y = span * (2 * station / stations - 1)
        reach = abs(y) / span
        setback = 0.0 if index == 0 else 0.165 + 0.112 * (index - 1)
        leading_edge = (
            2.94 - 0.17 * reach**1.7 - setback,
            y,
            0.085 + 0.036 * index * (0.45 + 0.85 * reach) - 0.012 * reach,
        )
        angle = math.radians(3 + index * (5 + 6 * reach))
        rings.append(airfoil(leading_edge, 0.20 if index == 0 else 0.145, angle, 0.11))
    return loft(rings, BODY if index == 3 else CARBON)


def front_wing() -> Shape:
    outline = round_corners(((2.83, 0.045), (2.80, 0.12), (2.60, 0.275), (2.27, 0.315), (2.24, 0.045)), 0.07)
    endplate = transform(
        side_plate(outline, 0.0, 0.014, BODY),
        Matrix.Translation((0.0, 0.935, 0.0)) @ Matrix.Translation((2.5, 0.0, 0.0))
        @ Matrix.Rotation(math.radians(-4), 4, "Z") @ Matrix.Translation((-2.5, 0.0, 0.0)),
    )
    foot = round_corners(((2.76, 0.93), (2.62, 0.985), (2.30, 0.985), (2.26, 0.93)), 0.04)
    footplate = extrude([(x, y, 0.05) for x, y in foot], (0.0, 0.0, 0.010), CARBON)
    return merge((*(front_wing_element(index) for index in range(4)), with_mirror(merge((endplate, footplate)))))


def straight_wing(leading_edge: Point2, chord: float, angle: float, half_span: float, material: str) -> Shape:
    stations = 8
    rings = []
    for station in range(stations + 1):
        y = half_span * (2 * station / stations - 1)
        dip = 0.018 * (1 - (y / half_span) ** 2)
        rings.append(airfoil((leading_edge[0], y, leading_edge[1] - dip), chord, math.radians(angle), 0.11))
    return loft(rings, material)


def endplate_lettering(y: float) -> Shape:
    lettering = text_shape("UNO", 0.17, 0.003, WHITE)
    direction = -1.0 if y > 0 else 1.0
    orientation = Matrix((
        (direction, 0.0, 0.0, -2.31),
        (0.0, 0.0, -direction, y),
        (0.0, 1.0, 0.0, 0.80),
        (0.0, 0.0, 0.0, 1.0),
    ))
    return transform(lettering, orientation)


def rear_wing() -> Shape:
    outline = round_corners(
        ((-2.06, 0.93), (-2.58, 0.97), (-2.58, 0.66), (-2.44, 0.52), (-2.40, 0.26), (-2.24, 0.26), (-2.06, 0.62)),
        0.07,
    )
    pylon = round_corners(((-2.05, 0.36), (-2.20, 0.34), (-2.33, 0.62), (-2.34, 0.80), (-2.20, 0.82), (-2.16, 0.62)), 0.05)
    return merge((
        straight_wing((-2.10, 0.835), 0.31, 9, 0.50, CARBON),
        straight_wing((-2.385, 0.905), 0.175, 30, 0.50, BODY),
        straight_wing((-2.24, 0.405), 0.15, 12, 0.49, CARBON),
        straight_wing((-2.34, 0.450), 0.12, 28, 0.49, CARBON),
        with_mirror(side_plate(outline, 0.505, 0.016, BODY)),
        with_mirror(side_plate(pylon, 0.055, 0.014, CARBON)),
        endplate_lettering(0.515),
        endplate_lettering(-0.515),
    ))


def suspension() -> Shape:
    front_hub_y, rear_hub_y = 0.74, 0.66
    arms: tuple[tuple[Point, Point, float], ...] = (
        ((1.46, 0.17, 0.50), (1.69, front_hub_y, 0.50), 0.050),
        ((1.94, 0.14, 0.45), (1.71, front_hub_y, 0.50), 0.050),
        ((1.42, 0.19, 0.28), (1.69, front_hub_y, 0.22), 0.050),
        ((1.96, 0.13, 0.24), (1.71, front_hub_y, 0.22), 0.050),
        ((1.62, 0.16, 0.53), (1.70, front_hub_y - 0.03, 0.25), 0.036),
        ((1.84, 0.14, 0.37), (1.84, front_hub_y, 0.37), 0.036),
        ((-1.45, 0.12, 0.47), (-1.74, rear_hub_y, 0.50), 0.050),
        ((-2.02, 0.07, 0.40), (-1.76, rear_hub_y, 0.50), 0.050),
        ((-1.42, 0.16, 0.22), (-1.74, rear_hub_y, 0.22), 0.050),
        ((-2.08, 0.08, 0.24), (-1.76, rear_hub_y, 0.22), 0.050),
        ((-1.58, 0.12, 0.52), (-1.74, rear_hub_y - 0.04, 0.25), 0.036),
    )
    links = [rod(start, end, width, 0.016, CARBON, sides=12) for start, end, width in arms]
    shaft = rod((REAR_AXLE_X, 0.05, 0.33), (REAR_AXLE_X, rear_hub_y, WHEEL_RADIUS), 0.044, 0.044, METAL, sides=14)
    return with_mirror(merge((*links, shaft)))


def tire(half_width: float) -> Shape:
    shoulder = (
        (0.232, 0.045), (0.250, 0.014), (0.272, 0.003), (0.298, 0.000),
        (0.324, 0.006), (0.344, 0.021), (0.356, 0.046), (WHEEL_RADIUS, 0.085),
    )
    outer = [(radius, half_width - inset) for radius, inset in shoulder]
    inner = [(radius, -y) for radius, y in reversed(outer)]
    return lathe([*outer, *inner], lambda _span, side: TIRE_BAND if side == 2 else TIRE, 64)


def rim(half_width: float) -> Shape:
    face = half_width - 0.012
    barrel = lathe(
        ((0.236, face - 0.05), (0.236, face), (0.224, face - 0.004), (0.214, face - 0.05), (0.214, 0.05 - face), (0.236, 0.05 - face)),
        METAL,
        64,
    )
    brake = lathe(((0.01, face - 0.10), (0.216, face - 0.10), (0.216, face - 0.12), (0.01, face - 0.12)), DARK, 40)
    drum = lathe(((0.01, 0.01 - face), (0.17, 0.01 - face), (0.215, 0.05 - face), (0.01, 0.05 - face)), CARBON, 40)
    hub = lathe(((0.004, face - 0.11), (0.058, face - 0.11), (0.050, face - 0.030), (0.004, face - 0.026)), METAL, 30)
    nut = lathe(((0.002, face - 0.04), (0.027, face - 0.04), (0.024, face + 0.002), (0.002, face + 0.002)), BODY, 12)
    spokes = [
        transform(spoke(face, lean), Matrix.Rotation(2 * math.pi * index / 7, 4, "Y"))
        for index in range(7)
        for lean in (-1, 1)
    ]
    return merge((barrel, brake, drum, hub, nut, *spokes))


def spoke(face: float, lean: int) -> Shape:
    rings = []
    for radius, width, front, back, shift in (
        (0.040, 0.026, 0.034, 0.075, 0.008),
        (0.130, 0.017, 0.022, 0.055, 0.026),
        (0.220, 0.020, 0.008, 0.045, 0.046),
    ):
        center = lean * shift
        rings.append([
            (center - width / 2, face - back, radius),
            (center - width * 0.38, face - front, radius),
            (center + width * 0.38, face - front, radius),
            (center + width / 2, face - back, radius),
        ])
    return loft(rings, METAL)


def add_wheels(materials: Materials, parent: bpy.types.Object) -> None:
    for axle, x, width in (
        ("Delantera", FRONT_AXLE_X, FRONT_WHEEL_WIDTH),
        ("Trasera", REAR_AXLE_X, REAR_WHEEL_WIDTH),
    ):
        mesh = build_mesh(f"Rueda{axle}", merge((tire(width / 2), rim(width / 2))), materials)
        for suffix, side in (("Izq", 1), ("Der", -1)):
            wheel = place_mesh(f"Rueda{axle}{suffix}", mesh, parent)
            wheel.location = (x, side * (CAR_HALF_WIDTH - width / 2), WHEEL_RADIUS)
            wheel.rotation_euler = (0.0, 0.0, 0.0 if side > 0 else math.pi)


def build_car(materials: Materials) -> bpy.types.Object:
    root = bpy.data.objects.new(CAR_ROOT_NAME, None)
    bpy.context.collection.objects.link(root)
    parts = {
        "Monocasco": monocoque(materials),
        "Cabina": merge((cockpit_details(), driver(), halo(), mirrors())),
        "CubiertaMotor": engine_cover(),
        "Pontones": sidepods(),
        "Fondo": merge((floor(), diffuser())),
        "AleronDelantero": front_wing(),
        "AleronTrasero": rear_wing(),
        "Suspension": suspension(),
    }
    for name, shape in parts.items():
        place_mesh(name, build_mesh(name, shape, materials), root)
    add_wheels(materials, root)
    return root
