import json
import math
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Vector

CAR_ROOT_NAME = "AutoF1"
CAR_CENTER = (0.2, 0.0, 0.2)
CAMERA_LOCATION = (3.4, -3.2, 1.7)
CAMERA_LENS_MM = 55
SUN_LOCATION = (2.0, -3.0, 5.0)
SUN_ENERGY = 3.0
RENDER_SAMPLES = 32
IMAGE_WIDTH = 960
IMAGE_HEIGHT = 540

ASSETS_DIRECTORY = Path(__file__).resolve().parent.parent / "mobile" / "assets"
CAR_FILE = ASSETS_DIRECTORY / "models" / "car.glb"
IMAGE_FILE = ASSETS_DIRECTORY / "images" / "car_fallback.png"

PALETTE = {
    "carroceria": ((0.78, 0.05, 0.06, 1.0), 0.35, 0.25),
    "detalle_blanco": ((0.92, 0.92, 0.92, 1.0), 0.4, 0.0),
    "fibra_carbono": ((0.05, 0.05, 0.06, 1.0), 0.45, 0.3),
    "neumatico": ((0.02, 0.02, 0.02, 1.0), 0.9, 0.0),
    "casco": ((0.98, 0.78, 0.05, 1.0), 0.25, 0.1),
}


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


def select_only(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for selected in objects:
        selected.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def car_hierarchy(car_root):
    return [car_root, *car_root.children_recursive]


def export_glb(target):
    bpy.ops.export_scene.gltf(
        filepath=str(target),
        export_format="GLB",
        use_selection=True,
        export_animations=False,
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


def aim_at(rig, target):
    rig.rotation_euler = (Vector(target) - rig.location).to_track_quat("-Z", "Y").to_euler()


def render_fallback_image():
    scene = bpy.context.scene
    camera = bpy.data.objects.new("Camara", bpy.data.cameras.new("Camara"))
    camera.location = CAMERA_LOCATION
    camera.data.lens = CAMERA_LENS_MM
    aim_at(camera, CAR_CENTER)
    scene.collection.objects.link(camera)
    scene.camera = camera
    sun = bpy.data.objects.new("Sol", bpy.data.lights.new("Sol", "SUN"))
    sun.location = SUN_LOCATION
    sun.data.energy = SUN_ENERGY
    aim_at(sun, CAR_CENTER)
    scene.collection.objects.link(sun)
    world = bpy.data.worlds.new("Ambiente")
    world.color = (0.6, 0.6, 0.65)
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.samples = RENDER_SAMPLES
    scene.render.resolution_x = IMAGE_WIDTH
    scene.render.resolution_y = IMAGE_HEIGHT
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = str(IMAGE_FILE)
    bpy.ops.render.render(write_still=True)


def verify_exports():
    car_json = read_glb_json(CAR_FILE)
    if not car_json.get("meshes"):
        raise RuntimeError("car.glb no trae mallas")
    if not IMAGE_FILE.is_file():
        raise RuntimeError("no se generó la imagen fija")
    return {
        CAR_FILE.name: f"{CAR_FILE.stat().st_size // 1024} KiB, {len(car_json['meshes'])} mallas",
        IMAGE_FILE.name: f"{IMAGE_FILE.stat().st_size // 1024} KiB",
    }


def main():
    CAR_FILE.parent.mkdir(parents=True, exist_ok=True)
    IMAGE_FILE.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    car_root = build_car(build_materials())
    select_only(car_hierarchy(car_root))
    export_glb(CAR_FILE)
    render_fallback_image()
    sys.stdout.write(f"Generado: {json.dumps(verify_exports(), ensure_ascii=False)}\n")


main()
