#!/usr/bin/env python3
"""
Blackout Dispatch — BD-033 / BD-036
Pipeline reutilizable Blender 5.3 -> glTF 2.0 (.glb) -> Godot 4.7.2 Forward+.

Convenciones aplicadas:
- 1 unidad Blender = 1 metro real.
- Frente del modelo hacia -Y en Blender (exporta a -Z adelante en Godot con +Y Up).
- PBR Metallic-Roughness + mapa ORM empaquetado (R=AO, G=Roughness, B=Metallic).
- Nodo obligatorio 'glTF Material Output' conectado al canal Rojo (Occlusion) para que
  glTF 2.0 no descarte Ambient Occlusion al exportar.
- Normal Map en espacio OpenGL (+Y arriba), colorespace Non-Color.
- Colisiones Jolt separadas mediante sufijos nativos de Godot (-colonly, -convcolonly).
- Opcion de exportar sin texturas embebidas (export_materials='PLACEHOLDER' o
  reemplazo por materiales .tres compartidos en Godot via EditorScenePostImport).
"""

from __future__ import annotations

import math
import os
import sys
from typing import Iterable

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector


def reset_empty_scene() -> bpy.types.Collection:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("BD036_ExportRoot")
    bpy.context.scene.collection.children.link(col)
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1.0
    return col


def get_or_create_gltf_output_group() -> bpy.types.ShaderNodeTree:
    name = "glTF Material Output"
    if name in bpy.data.node_groups:
        return bpy.data.node_groups[name]
    group = bpy.data.node_groups.new(name, "ShaderNodeTree")
    group.interface.new_socket("Occlusion", socket_type="NodeSocketFloat")
    group.nodes.new("NodeGroupOutput")
    gin = group.nodes.new("NodeGroupInput")
    gin.location = (-200, 0)
    return group


def _load_image(path: str, colorspace: str) -> bpy.types.Image:
    abspath = os.path.abspath(path)
    for img in bpy.data.images:
        if os.path.abspath(bpy.path.abspath(img.filepath)) == abspath:
            img.colorspace_settings.name = colorspace
            return img
    img = bpy.data.images.load(abspath)
    img.colorspace_settings.name = colorspace
    return img


def create_pbr_orm_material(
    name: str,
    tex_dir: str,
    tex_prefix: str,
    uv_scale: float = 1.0,
    has_emission: bool = False,
    emission_strength: float = 3.5,
    attach_gltf_ao: bool = True,
) -> bpy.types.Material:
    """Crea un material Principled BSDF compatible con glTF 2.0 + ORM + glTF Material Output AO."""
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (500, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    tex_coord.location = (-850, 0)
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.location = (-650, 0)
    mapping.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
    nt.links.new(tex_coord.outputs["UV"], mapping.inputs["Vector"])

    alb_path = os.path.join(tex_dir, f"{tex_prefix}_albedo.png")
    if os.path.isfile(alb_path):
        alb = nt.nodes.new("ShaderNodeTexImage")
        alb.location = (-360, 260)
        alb.image = _load_image(alb_path, "sRGB")
        nt.links.new(mapping.outputs["Vector"], alb.inputs["Vector"])
        nt.links.new(alb.outputs["Color"], bsdf.inputs["Base Color"])

    orm_path = os.path.join(tex_dir, f"{tex_prefix}_orm.png")
    if os.path.isfile(orm_path):
        orm = nt.nodes.new("ShaderNodeTexImage")
        orm.location = (-360, -20)
        orm.image = _load_image(orm_path, "Non-Color")
        nt.links.new(mapping.outputs["Vector"], orm.inputs["Vector"])
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        sep.location = (-80, -20)
        nt.links.new(orm.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

        if attach_gltf_ao:
            gltf_out = nt.nodes.new("ShaderNodeGroup")
            gltf_out.node_tree = get_or_create_gltf_output_group()
            gltf_out.location = (500, -180)
            nt.links.new(sep.outputs["Red"], gltf_out.inputs["Occlusion"])

    nrm_path = os.path.join(tex_dir, f"{tex_prefix}_normal.png")
    if os.path.isfile(nrm_path):
        nrm_img = nt.nodes.new("ShaderNodeTexImage")
        nrm_img.location = (-360, -320)
        nrm_img.image = _load_image(nrm_path, "Non-Color")
        nt.links.new(mapping.outputs["Vector"], nrm_img.inputs["Vector"])
        nrm_map = nt.nodes.new("ShaderNodeNormalMap")
        nrm_map.location = (-80, -320)
        nt.links.new(nrm_img.outputs["Color"], nrm_map.inputs["Color"])
        nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])

    if has_emission:
        em_path = os.path.join(tex_dir, f"{tex_prefix}_emission.png")
        if os.path.isfile(em_path):
            em_img = nt.nodes.new("ShaderNodeTexImage")
            em_img.location = (-360, -600)
            em_img.image = _load_image(em_path, "sRGB")
            nt.links.new(mapping.outputs["Vector"], em_img.inputs["Vector"])
            nt.links.new(em_img.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = emission_strength

    return mat


def add_box_uv(bm: bmesh.types.BMesh, scale: float = 0.4) -> None:
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            v = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (v.x * scale, v.y * scale)
            elif ax >= ay:
                loop[uv_layer].uv = (v.y * scale, v.z * scale)
            else:
                loop[uv_layer].uv = (v.x * scale, v.z * scale)


def create_mesh_object(
    name: str,
    col: bpy.types.Collection,
    mat: bpy.types.Material | None,
    bm: bmesh.types.BMesh,
    uv_scale: float = 0.4,
    bevel_width: float = 0.0,
    shade_auto_smooth: bool = False,
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    add_box_uv(bm, scale=uv_scale)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(f"{name}_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    if shade_auto_smooth:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))

    obj = bpy.data.objects.new(name, mesh)
    if mat is not None:
        obj.data.materials.append(mat)
    col.objects.link(obj)

    if bevel_width > 0.0:
        bev = obj.modifiers.new(name="Bevel", type="BEVEL")
        bev.width = bevel_width
        bev.segments = 2
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(32.0)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier="Bevel")
        obj.select_set(False)
    return obj


def add_box_collider(
    name: str,
    col: bpy.types.Collection,
    center: tuple[float, float, float],
    size: tuple[float, float, float],
    rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    suffix: str = "-convcolonly",
) -> bpy.types.Object:
    """Crea una caja de colision Jolt convexa sin renderizado usando el sufijo nativo de Godot."""
    bm = bmesh.new()
    mat = Matrix.Translation(Vector(center)) @ Euler(tuple(math.radians(a) for a in rot_deg)).to_matrix().to_4x4() @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(f"{name}{suffix}_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(f"{name}{suffix}", mesh)
    col.objects.link(obj)
    return obj


def count_object_triangles(objs: Iterable[bpy.types.Object]) -> int:
    total = 0
    for o in objs:
        if o.type == "MESH":
            for p in o.data.polygons:
                total += max(1, len(p.vertices) - 2)
    return total


def decimate_objects_to_budget(objs: Iterable[bpy.types.Object], target_tris: int) -> int:
    """Reduce poligonaje manteniendo UVs y silueta usando modificador Decimate COLLAPSE."""
    mesh_objs = [o for o in objs if o.type == "MESH"]
    current_tris = count_object_triangles(mesh_objs)
    if current_tris <= 0 or current_tris <= target_tris:
        return current_tris

    ratio = max(0.05, min(1.0, float(target_tris) / float(current_tris)))
    for o in mesh_objs:
        mod = o.modifiers.new(name="BD_Decimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.modifier_apply(modifier="BD_Decimate")
        o.select_set(False)
    return count_object_triangles(mesh_objs)


def apply_transforms_and_validate(col: bpy.types.Collection) -> dict[str, int]:
    """Aplica escala/rotacion limpia en todos los objetos de malla y devuelve estadisticas."""
    bpy.ops.object.select_all(action="DESELECT")
    mesh_count = 0
    total_tris = 0
    for o in col.objects:
        if o.type == "MESH":
            mesh_count += 1
            bpy.context.view_layer.objects.active = o
            o.select_set(True)
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
            o.select_set(False)
            for p in o.data.polygons:
                total_tris += max(1, len(p.vertices) - 2)
    return {"mesh_objects": mesh_count, "triangles": total_tris}


def export_godot_glb(
    glb_path: str,
    pack_textures: bool = False,
    export_materials: str = "EXPORT",
    export_image_format: str = "AUTO",
    export_animations: bool = True,
) -> dict[str, object]:
    """Exporta la escena actual a GLB compatible con Godot 4.7.2 Forward+."""
    os.makedirs(os.path.dirname(os.path.abspath(glb_path)), exist_ok=True)
    if pack_textures:
        bpy.ops.file.pack_all()

    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(glb_path),
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials=export_materials,
        export_image_format=export_image_format,
        export_animations=export_animations,
        export_skins=True,
        export_def_bones=True,
    )
    return {
        "glb_path": os.path.abspath(glb_path),
        "bytes": os.path.getsize(glb_path),
        "pack_textures": pack_textures,
        "export_materials": export_materials,
        "export_image_format": export_image_format,
    }


def _cli() -> None:
    if "--" not in sys.argv:
        return
    args = sys.argv[sys.argv.index("--") + 1 :]
    if len(args) < 2:
        print("Uso: blender --background <archivo.blend> --python blender_export_glb.py -- <salida.glb> [--pack] [--no-images]")
        sys.exit(2)
    out_glb = args[0]
    pack = "--pack" in args
    img_fmt = "NONE" if "--no-images" in args else "AUTO"
    res = export_godot_glb(out_glb, pack_textures=pack, export_materials="EXPORT", export_image_format=img_fmt)
    print("BD036_EXPORT_OK", res)


if __name__ == "__main__":
    _cli()
