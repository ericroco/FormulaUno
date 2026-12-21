import json
import math
import struct
import sys
from pathlib import Path

import bmesh
import bpy

ANIMATION_NAME = "VueltaCompleta"
FRAMES_PER_SECOND = 24
LAP_FRAMES = 120
TRACK_SEMI_AXIS_X = 14.0
TRACK_SEMI_AXIS_Y = 8.0
TRACK_WIDTH = 2.6
TRACK_SEGMENTS = 96
KERB_WIDTH = 0.35
CAR_ROOT_NAME = "AutoF1"
CAR_SCALE_IN_SCENE = 1.8

OUTPUT_DIRECTORY = Path(__file__).resolve().parent.parent / "mobile" / "assets" / "models"
CAR_FILE = OUTPUT_DIRECTORY / "f1_car.glb"
SCENE_FILE = OUTPUT_DIRECTORY / "race_scene.glb"

PALETTE = {
    "carroceria": ((0.78, 0.05, 0.06, 1.0), 0.35, 0.25),
    "detalle_blanco": ((0.92, 0.92, 0.92, 1.0), 0.4, 0.0),
    "fibra_carbono": ((0.05, 0.05, 0.06, 1.0), 0.45, 0.3),
    "neumatico": ((0.02, 0.02, 0.02, 1.0), 0.9, 0.0),
    "casco": ((0.98, 0.78, 0.05, 1.0), 0.25, 0.1),
    "asfalto": ((0.13, 0.13, 0.14, 1.0), 0.85, 0.0),
    "cesped": ((0.16, 0.45, 0.16, 1.0), 0.95, 0.0),
    "piano_rojo": ((0.8, 0.08, 0.08, 1.0), 0.6, 0.0),
    "piano_blanco": ((0.95, 0.95, 0.95, 1.0), 0.6, 0.0),
    "linea_meta": ((1.0, 1.0, 1.0, 1.0), 0.5, 0.0),
    "tronco": ((0.35, 0.22, 0.1, 1.0), 0.9, 0.0),
    "follaje": ((0.1, 0.35, 0.12, 1.0), 0.9, 0.0),
}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FRAMES_PER_SECOND
    scene.frame_start = 0
    scene.frame_end = LAP_FRAMES
    bpy.context.preferences.edit.keyframe_new_interpolation_type = "LINEAR"


def build_materials():
    materials = {}
    for name, (color, roughness, metallic) in PALETTE.items():
        material = bpy.data.materials.new(name)
        material.diffuse_color = color
        if material.node_tree is None:
            material.use_nodes = True
        shader = material.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = color
        shader.inputs["Roughness"].default_value = roughness
        shader.inputs["Metallic"].default_value = metallic
        materials[name] = material
    return materials


def finish_object(name, material, parent=None):
    created = bpy.context.active_object
    created.name = name
    created.data.materials.append(material)
    if parent is not None:
        created.parent = parent
    return created


def add_box(name, size, location, material, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    bpy.context.active_object.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish_object(name, material, parent)


def add_wheel(name, location, material, parent):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=20,
        radius=0.17,
        depth=0.15,
        location=location,
        rotation=(math.pi / 2, 0.0, 0.0),
    )
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    return finish_object(name, material, parent)


def build_car(materials):
    root = bpy.data.objects.new(CAR_ROOT_NAME, None)
    bpy.context.collection.objects.link(root)
    body = materials["carroceria"]
    carbon = materials["fibra_carbono"]
    white = materials["detalle_blanco"]
    add_box("Chasis", (1.8, 0.44, 0.18), (0.0, 0.0, 0.18), body, root)
    add_box("FranjaSuperior", (1.2, 0.1, 0.01), (0.1, 0.0, 0.275), white, root)
    bpy.ops.mesh.primitive_cone_add(
        vertices=4,
        radius1=0.16,
        radius2=0.03,
        depth=0.7,
        location=(1.22, 0.0, 0.15),
        rotation=(0.0, math.pi / 2, math.pi / 4),
    )
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    finish_object("Morro", body, root)
    add_box("AleronDelantero", (0.22, 0.9, 0.03), (1.48, 0.0, 0.06), carbon, root)
    add_box("PlacaDelanteraIzq", (0.24, 0.02, 0.1), (1.48, 0.45, 0.09), body, root)
    add_box("PlacaDelanteraDer", (0.24, 0.02, 0.1), (1.48, -0.45, 0.09), body, root)
    add_box("AleronTrasero", (0.2, 0.7, 0.03), (-0.98, 0.0, 0.5), carbon, root)
    add_box("SoporteTraseroIzq", (0.06, 0.02, 0.3), (-0.95, 0.12, 0.35), carbon, root)
    add_box("SoporteTraseroDer", (0.06, 0.02, 0.3), (-0.95, -0.12, 0.35), carbon, root)
    add_box("PontonIzq", (0.8, 0.2, 0.16), (-0.05, 0.3, 0.17), body, root)
    add_box("PontonDer", (0.8, 0.2, 0.16), (-0.05, -0.3, 0.17), body, root)
    add_box("TomaDeAire", (0.5, 0.16, 0.18), (-0.3, 0.0, 0.34), body, root)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.1, location=(0.15, 0.0, 0.33))
    finish_object("Casco", materials["casco"], root)
    tire = materials["neumatico"]
    add_wheel("RuedaDelanteraIzq", (0.78, 0.36, 0.17), tire, root)
    add_wheel("RuedaDelanteraDer", (0.78, -0.36, 0.17), tire, root)
    add_wheel("RuedaTraseraIzq", (-0.72, 0.38, 0.17), tire, root)
    add_wheel("RuedaTraseraDer", (-0.72, -0.38, 0.17), tire, root)
    return root


def ellipse_point(angle, offset=0.0):
    normal_x = TRACK_SEMI_AXIS_Y * math.cos(angle)
    normal_y = TRACK_SEMI_AXIS_X * math.sin(angle)
    normal_length = math.hypot(normal_x, normal_y)
    return (
        TRACK_SEMI_AXIS_X * math.cos(angle) + offset * normal_x / normal_length,
        TRACK_SEMI_AXIS_Y * math.sin(angle) + offset * normal_y / normal_length,
    )


def ring_mesh(name, inner_offset, outer_offset, height, materials_by_face):
    mesh = bpy.data.meshes.new(name)
    track_object = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(track_object)
    material_slots = list(dict.fromkeys(materials_by_face))
    for material in material_slots:
        mesh.materials.append(material)
    builder = bmesh.new()
    inner = []
    outer = []
    for segment in range(TRACK_SEGMENTS):
        angle = 2.0 * math.pi * segment / TRACK_SEGMENTS
        inner_x, inner_y = ellipse_point(angle, inner_offset)
        outer_x, outer_y = ellipse_point(angle, outer_offset)
        inner.append(builder.verts.new((inner_x, inner_y, height)))
        outer.append(builder.verts.new((outer_x, outer_y, height)))
    for segment in range(TRACK_SEGMENTS):
        following = (segment + 1) % TRACK_SEGMENTS
        face = builder.faces.new((inner[segment], outer[segment], outer[following], inner[following]))
        face.material_index = material_slots.index(materials_by_face[segment % len(materials_by_face)])
    builder.to_mesh(mesh)
    builder.free()
    return track_object


def build_track(materials):
    half_width = TRACK_WIDTH / 2.0
    ring_mesh("Asfalto", -half_width, half_width, 0.0, [materials["asfalto"]])
    kerb_pattern = [materials["piano_rojo"], materials["piano_blanco"]]
    ring_mesh("PianoExterior", half_width, half_width + KERB_WIDTH, 0.005, kerb_pattern)
    ring_mesh("PianoInterior", -half_width - KERB_WIDTH, -half_width, 0.005, kerb_pattern)
    bpy.ops.mesh.primitive_circle_add(vertices=64, radius=1.0, fill_type="NGON", location=(0.0, 0.0, -0.02))
    grass = bpy.context.active_object
    grass.scale = (TRACK_SEMI_AXIS_X + 5.0, TRACK_SEMI_AXIS_Y + 5.0, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    finish_object("Cesped", materials["cesped"])
    add_box(
        "LineaDeMeta",
        (TRACK_WIDTH, 0.3, 0.01),
        (TRACK_SEMI_AXIS_X, 0.0, 0.01),
        materials["linea_meta"],
    )
    build_trees(materials)


def build_trees(materials):
    tree_spots = [(-6.0, 2.5), (-3.0, -3.0), (0.0, 3.2), (3.5, -2.2), (6.5, 2.0), (-8.5, -1.0)]
    for index, (x, y) in enumerate(tree_spots):
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.12, depth=0.6, location=(x, y, 0.3))
        finish_object(f"Tronco{index}", materials["tronco"])
        bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.6, depth=1.4, location=(x, y, 1.2))
        finish_object(f"Copa{index}", materials["follaje"])


def heading_at(angle):
    tangent_x = -TRACK_SEMI_AXIS_X * math.sin(angle)
    tangent_y = TRACK_SEMI_AXIS_Y * math.cos(angle)
    return math.atan2(tangent_y, tangent_x)


def unwrap(previous, current):
    while current - previous > math.pi:
        current -= 2.0 * math.pi
    while current - previous < -math.pi:
        current += 2.0 * math.pi
    return current


def animate_lap(car_root):
    previous_heading = heading_at(0.0)
    for frame in range(LAP_FRAMES + 1):
        angle = 2.0 * math.pi * frame / LAP_FRAMES
        x, y = ellipse_point(angle)
        heading = unwrap(previous_heading, heading_at(angle))
        previous_heading = heading
        car_root.location = (x, y, 0.0)
        car_root.rotation_euler = (0.0, 0.0, heading)
        car_root.keyframe_insert(data_path="location", frame=frame)
        car_root.keyframe_insert(data_path="rotation_euler", frame=frame)
    car_root.animation_data.action.name = ANIMATION_NAME


def select_only(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for selected in objects:
        selected.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def car_hierarchy(car_root):
    return [car_root, *car_root.children_recursive]


def export_glb(target, use_selection, with_animation):
    bpy.ops.export_scene.gltf(
        filepath=str(target),
        export_format="GLB",
        use_selection=use_selection,
        export_animations=with_animation,
        export_apply=True,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
    )


def read_glb_json(target):
    data = target.read_bytes()
    magic, _version, _length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise RuntimeError(f"{target.name} no es un GLB válido")
    chunk_length, _chunk_type = struct.unpack_from("<II", data, 12)
    return json.loads(data[20 : 20 + chunk_length].decode("utf-8"))


def verify_exports():
    car_json = read_glb_json(CAR_FILE)
    scene_json = read_glb_json(SCENE_FILE)
    animation_names = [animation.get("name") for animation in scene_json.get("animations", [])]
    if ANIMATION_NAME not in animation_names:
        raise RuntimeError(f"race_scene.glb no trae la animación {ANIMATION_NAME}: {animation_names}")
    if car_json.get("animations"):
        raise RuntimeError("f1_car.glb no debería traer animaciones")
    return {
        "f1_car.glb": f"{CAR_FILE.stat().st_size // 1024} KiB, {len(car_json.get('meshes', []))} mallas",
        "race_scene.glb": f"{SCENE_FILE.stat().st_size // 1024} KiB, animaciones {animation_names}",
    }


def main():
    OUTPUT_DIRECTORY.mkdir(parents=True, exist_ok=True)
    reset_scene()
    materials = build_materials()
    car_root = build_car(materials)
    select_only(car_hierarchy(car_root))
    export_glb(CAR_FILE, use_selection=True, with_animation=False)
    build_track(materials)
    car_root.scale = (CAR_SCALE_IN_SCENE,) * 3
    animate_lap(car_root)
    export_glb(SCENE_FILE, use_selection=False, with_animation=True)
    summary = verify_exports()
    sys.stdout.write(f"Modelos generados en {OUTPUT_DIRECTORY}: {json.dumps(summary, ensure_ascii=False)}\n")


main()
