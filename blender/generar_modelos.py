from __future__ import annotations

import json
import struct
import sys
from dataclasses import dataclass
from pathlib import Path

import bpy
from mathutils import Vector

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(SCRIPT_DIRECTORY))

from monoplaza import build_car

ASSETS_DIRECTORY = SCRIPT_DIRECTORY.parent / "mobile" / "assets"
CAR_FILE = ASSETS_DIRECTORY / "models" / "car.glb"
IMAGE_FILE = ASSETS_DIRECTORY / "images" / "car_fallback.png"
GLB_MAGIC = 0x46546C67
MAXIMUM_CAR_BYTES = 4 * 1024 * 1024

CAR_CENTER = (0.22, 0.0, 0.40)
CAMERA_LOCATION = (6.4, -7.0, 3.2)
CAMERA_LENS_MM = 55
RENDER_SAMPLES = 96
IMAGE_WIDTH = 960
IMAGE_HEIGHT = 540
AMBIENT_COLOR = (0.55, 0.57, 0.62)
AREA_LIGHTS = (
    ((2.5, -4.5, 5.0), 5.0, 620.0),
    ((5.5, 2.5, 3.0), 3.0, 260.0),
    ((-4.5, 2.0, 4.5), 4.0, 380.0),
)


@dataclass(frozen=True)
class Finish:
    color: tuple[float, float, float]
    roughness: float
    metallic: float = 0.0
    coat: float = 0.0
    emission: float = 0.0


PALETTE = {
    "carroceria": Finish((0.62, 0.012, 0.018), 0.32, 0.15, coat=1.0),
    "detalle_blanco": Finish((0.86, 0.86, 0.86), 0.32, coat=1.0),
    "fibra_carbono": Finish((0.030, 0.031, 0.035), 0.36, 0.2),
    "neumatico": Finish((0.014, 0.014, 0.015), 0.82),
    "banda_neumatico": Finish((0.90, 0.52, 0.01), 0.6),
    "llanta": Finish((0.30, 0.31, 0.33), 0.3, 1.0),
    "casco": Finish((0.92, 0.55, 0.01), 0.25, coat=1.0),
    "visor": Finish((0.01, 0.012, 0.02), 0.06, 0.4),
    "interior": Finish((0.006, 0.006, 0.007), 0.75),
    "traje": Finish((0.03, 0.05, 0.16), 0.8),
    "luz_trasera": Finish((0.80, 0.01, 0.01), 0.4, emission=2.0),
}


def build_material(name: str, finish: Finish) -> bpy.types.Material:
    material = bpy.data.materials.new(name)
    color = (*finish.color, 1.0)
    material.diffuse_color = color
    if material.node_tree is None:
        material.use_nodes = True
    inputs = material.node_tree.nodes.get("Principled BSDF").inputs
    inputs["Base Color"].default_value = color
    inputs["Roughness"].default_value = finish.roughness
    inputs["Metallic"].default_value = finish.metallic
    inputs["Coat Weight"].default_value = finish.coat
    inputs["Coat Roughness"].default_value = 0.06
    inputs["Emission Color"].default_value = color
    inputs["Emission Strength"].default_value = finish.emission
    return material


def build_materials() -> dict[str, bpy.types.Material]:
    return {name: build_material(name, finish) for name, finish in PALETTE.items()}


def export_glb(car_root: bpy.types.Object, target: Path) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for selected in (car_root, *car_root.children_recursive):
        selected.select_set(True)
    bpy.context.view_layer.objects.active = car_root
    bpy.ops.export_scene.gltf(
        filepath=str(target),
        export_format="GLB",
        use_selection=True,
        export_animations=False,
        export_texcoords=False,
        export_yup=True,
        export_cameras=False,
        export_lights=False,
    )


def read_glb_json(target: Path) -> dict:
    data = target.read_bytes()
    magic, _version, _length = struct.unpack_from("<III", data, 0)
    if magic != GLB_MAGIC:
        raise RuntimeError(f"{target.name} no es un GLB válido")
    chunk_length, _chunk_type = struct.unpack_from("<II", data, 12)
    return json.loads(data[20 : 20 + chunk_length].decode("utf-8"))


def aim_at(rig: bpy.types.Object, target: tuple[float, float, float]) -> None:
    rig.rotation_euler = (Vector(target) - rig.location).to_track_quat("-Z", "Y").to_euler()


def add_studio_lights() -> None:
    scene = bpy.context.scene
    for index, (location, size, energy) in enumerate(AREA_LIGHTS):
        light = bpy.data.objects.new(f"Luz{index}", bpy.data.lights.new(f"Luz{index}", "AREA"))
        light.location = location
        light.data.size = size
        light.data.energy = energy
        aim_at(light, CAR_CENTER)
        scene.collection.objects.link(light)
    world = bpy.data.worlds.new("Ambiente")
    world.color = AMBIENT_COLOR
    scene.world = world


def add_shadow_catcher() -> None:
    bpy.ops.mesh.primitive_plane_add(size=30)
    bpy.context.active_object.is_shadow_catcher = True


def add_camera(location: tuple[float, float, float], lens: float) -> None:
    scene = bpy.context.scene
    camera = bpy.data.objects.new("Camara", bpy.data.cameras.new("Camara"))
    camera.location = location
    camera.data.lens = lens
    aim_at(camera, CAR_CENTER)
    scene.collection.objects.link(camera)
    scene.camera = camera


def render_image(target: Path, samples: int) -> None:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.render.resolution_x = IMAGE_WIDTH
    scene.render.resolution_y = IMAGE_HEIGHT
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = str(target)
    bpy.ops.render.render(write_still=True)


def count_triangles(car_json: dict) -> int:
    accessors = car_json["accessors"]
    meshes = car_json["meshes"]
    return sum(
        accessors[primitive["indices"]]["count"] // 3
        for node in car_json["nodes"]
        if "mesh" in node
        for primitive in meshes[node["mesh"]]["primitives"]
    )


def verify_exports() -> dict[str, str]:
    car_json = read_glb_json(CAR_FILE)
    if not car_json.get("meshes"):
        raise RuntimeError("car.glb no trae mallas")
    if car_json.get("extensionsRequired"):
        raise RuntimeError("car.glb exige extensiones que el visor no puede cargar sin red")
    if CAR_FILE.stat().st_size > MAXIMUM_CAR_BYTES:
        raise RuntimeError("car.glb pesa demasiado para el celular")
    if not IMAGE_FILE.is_file():
        raise RuntimeError("no se generó la imagen fija")
    return {
        CAR_FILE.name: f"{CAR_FILE.stat().st_size // 1024} KiB, {count_triangles(car_json)} triángulos",
        IMAGE_FILE.name: f"{IMAGE_FILE.stat().st_size // 1024} KiB",
    }


def main() -> None:
    CAR_FILE.parent.mkdir(parents=True, exist_ok=True)
    IMAGE_FILE.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    export_glb(build_car(build_materials()), CAR_FILE)
    add_studio_lights()
    add_shadow_catcher()
    add_camera(CAMERA_LOCATION, CAMERA_LENS_MM)
    render_image(IMAGE_FILE, RENDER_SAMPLES)
    sys.stdout.write(f"Generado: {json.dumps(verify_exports(), ensure_ascii=False)}\n")


if __name__ == "__main__":
    main()
