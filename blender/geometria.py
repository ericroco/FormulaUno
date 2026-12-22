from __future__ import annotations

import math
from collections.abc import Callable, Iterable, Mapping, Sequence
from dataclasses import dataclass

import bmesh
import bpy
from mathutils import Matrix, Vector

Point = tuple[float, float, float]
Point2 = tuple[float, float]
Row = tuple[float, ...]
MaterialRule = Callable[[int, int], str]
Materials = Mapping[str, bpy.types.Material]

SHARP_EDGE_ANGLE = math.radians(38)


@dataclass(frozen=True)
class Shape:
    vertices: tuple[Point, ...]
    faces: tuple[tuple[int, ...], ...]
    materials: tuple[str, ...]


def merge(shapes: Iterable[Shape]) -> Shape:
    vertices: list[Point] = []
    faces: list[tuple[int, ...]] = []
    materials: list[str] = []
    for shape in shapes:
        offset = len(vertices)
        vertices.extend(shape.vertices)
        faces.extend(tuple(index + offset for index in face) for face in shape.faces)
        materials.extend(shape.materials)
    return Shape(tuple(vertices), tuple(faces), tuple(materials))


def transform(shape: Shape, matrix: Matrix) -> Shape:
    moved = tuple(tuple(matrix @ Vector(vertex)) for vertex in shape.vertices)
    return Shape(moved, shape.faces, shape.materials)


def with_mirror(shape: Shape) -> Shape:
    flipped = Shape(
        tuple((x, -y, z) for x, y, z in shape.vertices),
        tuple(tuple(reversed(face)) for face in shape.faces),
        shape.materials,
    )
    return merge((shape, flipped))


def loft(
    rings: Sequence[Sequence[Point]],
    material: str | MaterialRule,
    caps: tuple[str, str] | None = None,
    looped: bool = False,
) -> Shape:
    sides = len(rings[0])
    rule = material if callable(material) else lambda _span, _side: material
    spans = len(rings) if looped else len(rings) - 1
    faces: list[tuple[int, ...]] = []
    materials: list[str] = []
    for span in range(spans):
        start = span * sides
        end = ((span + 1) % len(rings)) * sides
        for side in range(sides):
            following = (side + 1) % sides
            faces.append((start + side, start + following, end + following, end + side))
            materials.append(rule(span, side))
    if not looped:
        last = (len(rings) - 1) * sides
        faces.extend((tuple(range(sides)), tuple(range(last, last + sides))))
        materials.extend(caps or (rule(0, 0), rule(spans - 1, 0)))
    vertices = tuple(tuple(point) for ring in rings for point in ring)
    return Shape(vertices, tuple(faces), tuple(materials))


def _monotone_slopes(keys: Sequence[float], values: Sequence[float]) -> list[float]:
    deltas = [
        (values[index + 1] - values[index]) / (keys[index + 1] - keys[index])
        for index in range(len(keys) - 1)
    ]
    inner = [
        2 * before * after / (before + after) if before * after > 0 else 0.0
        for before, after in zip(deltas, deltas[1:])
    ]
    return [deltas[0], *inner, deltas[-1]]


def sample_row(rows: Sequence[Row], key: float) -> Row:
    keys = [row[0] for row in rows]
    direction = 1 if keys[-1] > keys[0] else -1
    index = next(
        (position for position in range(len(keys) - 2) if direction * (keys[position + 1] - key) > 0),
        len(keys) - 2,
    )
    width = keys[index + 1] - keys[index]
    ratio = (key - keys[index]) / width
    squared, cubed = ratio**2, ratio**3
    result = [key]
    for column in list(zip(*rows))[1:]:
        slopes = _monotone_slopes(keys, column)
        result.append(
            (2 * cubed - 3 * squared + 1) * column[index]
            + (cubed - 2 * squared + ratio) * width * slopes[index]
            + (3 * squared - 2 * cubed) * column[index + 1]
            + (cubed - squared) * width * slopes[index + 1]
        )
    return tuple(result)


def smooth_rows(rows: Sequence[Row], steps: int) -> list[Row]:
    keys = [
        first[0] + (second[0] - first[0]) * step / steps
        for first, second in zip(rows, rows[1:])
        for step in range(steps)
    ]
    return [sample_row(rows, key) for key in (*keys, rows[-1][0])]


def superellipse(half_width: float, low: float, high: float, exponent: float, sides: int) -> list[Point2]:
    middle, half_height, power = (low + high) / 2, (high - low) / 2, 2 / exponent
    points = []
    for side in range(sides):
        angle = 2 * math.pi * side / sides
        cosine, sine = math.cos(angle), math.sin(angle)
        points.append((
            math.copysign(abs(cosine) ** power, cosine) * half_width,
            middle + math.copysign(abs(sine) ** power, sine) * half_height,
        ))
    return points


def side_angle(side: int, sides: int) -> float:
    return 360 * (side + 0.5) / sides


def intake_rings(ring: Sequence[Point], depth: float, scale: float) -> list[list[Point]]:
    center = sum((Vector(point) for point in ring), Vector()) / len(ring)
    lip = [center + (Vector(point) - center) * scale for point in ring]
    bottom = [point + Vector((-depth, 0.0, 0.0)) for point in lip]
    return [[tuple(point) for point in bottom], [tuple(point) for point in lip]]


def ellipsoid(center: Point, radii: Point, rings: int, sides: int, material: str | MaterialRule) -> Shape:
    levels = [math.pi * (step + 0.5) / rings - math.pi / 2 for step in range(rings)]
    return loft(
        [
            [
                (
                    center[0] + radii[0] * math.cos(level) * math.cos(2 * math.pi * side / sides),
                    center[1] + radii[1] * math.cos(level) * math.sin(2 * math.pi * side / sides),
                    center[2] + radii[2] * math.sin(level),
                )
                for side in range(sides)
            ]
            for level in levels
        ],
        material,
    )


def extrude(outline: Sequence[Point], offset: Point, material: str) -> Shape:
    shift = Vector(offset)
    near = [tuple(Vector(point) - shift / 2) for point in outline]
    far = [tuple(Vector(point) + shift / 2) for point in outline]
    return loft([near, far], material)


def side_plate(outline: Sequence[Point2], y: float, thickness: float, material: str) -> Shape:
    return extrude([(x, y, z) for x, z in outline], (0.0, thickness, 0.0), material)


def round_corners(outline: Sequence[Point2], radius: float, steps: int = 4) -> list[Point2]:
    rounded: list[Point2] = []
    for index, corner in enumerate(outline):
        vertex = Vector(corner)
        before = Vector(outline[index - 1]) - vertex
        after = Vector(outline[(index + 1) % len(outline)]) - vertex
        start = vertex + before.normalized() * min(radius, before.length * 0.45)
        end = vertex + after.normalized() * min(radius, after.length * 0.45)
        for step in range(steps + 1):
            ratio = step / steps
            point = start * (1 - ratio) ** 2 + vertex * 2 * ratio * (1 - ratio) + end * ratio**2
            rounded.append(tuple(point))
    return rounded


def rod(start: Point, end: Point, width: float, thickness: float, material: str, sides: int = 10) -> Shape:
    axis = (Vector(end) - Vector(start)).normalized()
    reference = Vector((1.0, 0.0, 0.0)) if abs(axis.x) < 0.9 else Vector((0.0, 1.0, 0.0))
    wide = (reference - axis * reference.dot(axis)).normalized()
    narrow = axis.cross(wide)
    offsets = [
        wide * math.cos(2 * math.pi * side / sides) * width / 2
        + narrow * math.sin(2 * math.pi * side / sides) * thickness / 2
        for side in range(sides)
    ]
    return loft([[tuple(Vector(tip) + offset) for offset in offsets] for tip in (start, end)], material)


def smooth_path(points: Sequence[Point], steps: int) -> list[Vector]:
    vectors = [Vector(point) for point in points]
    padded = [2 * vectors[0] - vectors[1], *vectors, 2 * vectors[-1] - vectors[-2]]
    path = []
    for before, start, end, after in zip(padded, padded[1:], padded[2:], padded[3:]):
        for step in range(steps):
            ratio = step / steps
            path.append(0.5 * (
                2 * start
                + (end - before) * ratio
                + (2 * before - 5 * start + 4 * end - after) * ratio**2
                + (3 * start - before - 3 * end + after) * ratio**3
            ))
    return [*path, vectors[-1]]


def tube(path: Sequence[Vector], radius: float, material: str, closed: bool = False, sides: int = 10) -> Shape:
    count = len(path)
    rings = []
    normal = Vector((0.0, 0.0, 1.0))
    for index, point in enumerate(path):
        following = path[(index + 1) % count] if closed else path[min(index + 1, count - 1)]
        previous = path[index - 1] if closed else path[max(index - 1, 0)]
        tangent = (following - previous).normalized()
        normal = (normal - tangent * normal.dot(tangent)).normalized()
        binormal = tangent.cross(normal)
        rings.append([
            tuple(
                point
                + normal * math.cos(2 * math.pi * side / sides) * radius
                + binormal * math.sin(2 * math.pi * side / sides) * radius
            )
            for side in range(sides)
        ])
    return loft(rings, material, looped=closed)


def lathe(profile: Sequence[Point2], material: str | MaterialRule, segments: int) -> Shape:
    rings = [
        [
            (radius * math.sin(2 * math.pi * step / segments), y, radius * math.cos(2 * math.pi * step / segments))
            for radius, y in profile
        ]
        for step in range(segments)
    ]
    return loft(rings, material, looped=True)


def airfoil(leading_edge: Point, chord: float, angle: float, thickness: float, samples: int = 9) -> list[Point]:
    ratios = [0.5 - 0.5 * math.cos(math.pi * step / samples) for step in range(samples + 1)]

    def height(ratio: float, side: int) -> float:
        half = 5 * thickness * (
            0.2969 * math.sqrt(ratio) - 0.126 * ratio - 0.3516 * ratio**2 + 0.2843 * ratio**3 - 0.0936 * ratio**4
        )
        return side * max(half, 0.012) - 0.32 * ratio * (1 - ratio)

    contour = [(ratio, height(ratio, 1)) for ratio in ratios]
    contour += [(ratio, height(ratio, -1)) for ratio in reversed(ratios)]
    cosine, sine = math.cos(angle), math.sin(angle)
    return [
        (
            leading_edge[0] - chord * (along * cosine - across * sine),
            leading_edge[1],
            leading_edge[2] + chord * (along * sine + across * cosine),
        )
        for along, across in contour
    ]


def _orient_faces_outwards(mesh: bpy.types.Mesh) -> None:
    editable = bmesh.new()
    editable.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(editable, faces=editable.faces)
    editable.to_mesh(mesh)
    editable.free()


def build_mesh(name: str, shape: Shape, materials: Materials) -> bpy.types.Mesh:
    slots = {material_name: index for index, material_name in enumerate(materials)}
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(shape.vertices, [], shape.faces)
    for material in materials.values():
        mesh.materials.append(material)
    mesh.polygons.foreach_set("material_index", [slots[material] for material in shape.materials])
    _orient_faces_outwards(mesh)
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=SHARP_EDGE_ANGLE)
    return mesh


def place_mesh(name: str, mesh: bpy.types.Mesh, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    placed = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(placed)
    placed.parent = parent
    return placed


def _evaluated_shape(source: bpy.types.Object, material_of: Callable[[int], str]) -> Shape:
    bpy.context.view_layer.update()
    evaluated = source.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = evaluated.to_mesh()
    shape = Shape(
        tuple(tuple(vertex.co) for vertex in mesh.vertices),
        tuple(tuple(polygon.vertices) for polygon in mesh.polygons),
        tuple(material_of(polygon.material_index) for polygon in mesh.polygons),
    )
    evaluated.to_mesh_clear()
    return shape


def subtract(target: Shape, cutter: Shape, materials: Materials) -> Shape:
    names = tuple(materials)
    carved = place_mesh("Tallado", build_mesh("Tallado", target, materials))
    tool = place_mesh("Fresa", build_mesh("Fresa", cutter, materials))
    modifier = carved.modifiers.new("Corte", "BOOLEAN")
    modifier.operation = "DIFFERENCE"
    modifier.solver = "EXACT"
    modifier.object = tool
    result = _evaluated_shape(carved, lambda index: names[index])
    for temporary in (carved, tool):
        bpy.data.objects.remove(temporary)
    return result


def text_shape(text: str, size: float, depth: float, material: str) -> Shape:
    curve = bpy.data.curves.new("Texto", "FONT")
    curve.body = text
    curve.size = size
    curve.extrude = depth
    curve.resolution_u = 3
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    lettering = bpy.data.objects.new("Texto", curve)
    bpy.context.collection.objects.link(lettering)
    shape = _evaluated_shape(lettering, lambda _index: material)
    bpy.data.objects.remove(lettering)
    return shape
