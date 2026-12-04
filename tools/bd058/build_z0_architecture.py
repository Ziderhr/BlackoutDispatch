#!/usr/bin/env python3
"""
BD-058 Primera Fase — Reconstrucción Arquitectónica de Alta Fidelidad para Z0 (Entrada y Recepción)
Genera `assets/models/bd058/z0_visuals.glb` respetando milimétricamente las cotas de
`scenes/bd046/modules/z0.tscn` (`12.0 x 9.0 x 3.60 m`, origen local Godot X:0..12, Y:0..3.6, Z:0..-9).

Reutiliza props CC0 verificados de Poly Haven ya presentes en `assets/models/bd051/z3_visuals.glb`
(despiece limpio + optimización de polígonos) y modela en Blender arquitectura Anti-Cartón:
  - Losa de hormigón con juntas reales de dilatación, rejillas de drenaje, registro y charcos SSR.
  - Muros modulados, zócalos antihumedad, rieles de choque, pilastras con cantoneras de acero y vigas I.
  - Compuerta estanca norte (`PressureSeal` -25m) + señalética oficial `Erebus Grid Systems`.
  - Red aérea de bandejas portacables con haces curvos, ductos HVAC, tuberías verde pizarra con bridas y válvulas.
  - Plafones fluorescentes conmutables (`FluoFixture_1..4` / `Fluo_Tube_1..4`) y 4 apliques de emergencia enjaulados.
  - Mobiliario y narrativa sobre `ReceptionDesk`, muro Oeste y tablero `FieldMap`.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO_ROOT / "tools/pipeline"))

from blender_export_glb import export_godot_glb, reset_empty_scene

Z3_SOURCE_GLB = REPO_ROOT / "assets/models/bd051/z3_visuals.glb"
ART_SRC = REPO_ROOT / "assets/art_src/bd058"
OUT_GLB = REPO_ROOT / "assets/models/bd058/z0_visuals.glb"


def gpos(gx: float, gy: float, gz: float) -> Vector:
    """Convierte coordenada local Godot Z0 (X, Y arriba, Z norte negativo) a Blender (+Z arriba, +Y norte)."""
    return Vector((gx, -gz, gy))


def _flat_mat(name: str, rgba: tuple[float, float, float, float]) -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = 0.72
    return mat


def load_z0_materials() -> dict[str, bpy.types.Material]:
    names = [
        "mat_z0_concrete_wall",
        "mat_z0_concrete_dado",
        "mat_z0_concrete_floor",
        "mat_z0_concrete_ceiling",
        "mat_z0_steel_dark",
        "mat_z0_steel_beam",
        "mat_z0_galvanized",
        "mat_z0_diamond_plate",
        "mat_z0_pipe_green",
        "mat_z0_hazard_chevron",
        "mat_z0_wet_puddle",
        "mat_sign_z0_erebus_main",
        "mat_sign_z0_sector_z1",
        "mat_sign_z0_sector_z5ne",
        "mat_sign_z0_field_map",
        "mat_sign_z0_hazard_hv",
        "mat_z0_prop_id_badge",
        "mat_z0_prop_doc_form",
        "mat_z0_valve_red",
        "mat_z0_rubber_cable",
        "mat_z0_emergency_glass",
        "mat_z0_fluo_tube",
        "mat_z0_door_glass",
    ]
    return {n: _flat_mat(n, (0.4, 0.45, 0.46, 1.0)) for n in names}


def _apply_box_uv(bm: bmesh.types.BMesh, scale: float = 0.5) -> None:
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            p = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (p.x * scale, p.y * scale)
            elif ax >= ay and ax >= az:
                loop[uv_layer].uv = (p.y * scale, p.z * scale)
            else:
                loop[uv_layer].uv = (p.x * scale, p.z * scale)


def _create_obj(name: str, col: bpy.types.Collection, mat: bpy.types.Material, bm: bmesh.types.BMesh, uv_scale: float = 0.5, smooth: bool = False) -> bpy.types.Object:
    bmesh.ops.triangulate(bm, faces=bm.faces)
    _apply_box_uv(bm, scale=uv_scale)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(f"{name}_Mesh")
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for poly in me.polygons:
            poly.use_smooth = True
    obj = bpy.data.objects.new(name, me)
    obj.data.materials.append(mat)
    col.objects.link(obj)
    return obj


def _add_beveled_box(
    bm: bmesh.types.BMesh,
    center_g: tuple[float, float, float],
    size_g: tuple[float, float, float],
    rot_deg_bl: tuple[float, float, float] = (0.0, 0.0, 0.0),
    bevel: float = 0.008,
    segments: int = 2,
) -> None:
    c = gpos(*center_g)
    sx, sy_g, sz_g = size_g
    rot = Euler([math.radians(a) for a in rot_deg_bl], "XYZ").to_matrix().to_4x4()
    scale = Matrix.Diagonal((sx, sz_g, sy_g, 1.0))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation(c) @ rot @ scale)
    if bevel > 0.0005:
        edges = list({e for v in res["verts"] for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=segments, affect="EDGES")


def _add_swept_tube(
    bm: bmesh.types.BMesh,
    pts_g: list[tuple[float, float, float]],
    radius: float,
    segs: int = 16,
    flanges_at: list[int] | None = None,
) -> None:
    if len(pts_g) < 2:
        return
    pts = [gpos(*p) for p in pts_g]
    rings = []
    prev_n = Vector((0, 0, 1))
    for i, p in enumerate(pts):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = ((pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized())
            if t.length < 1e-5:
                t = (pts[i] - pts[i - 1]).normalized()
            t.normalize()
        up = Vector((0, 0, 1)) if abs(t.z) < 0.92 else Vector((1, 0, 0))
        n = t.cross(up).normalized()
        if i > 0 and n.dot(prev_n) < 0:
            n = -n
        prev_n = n
        b = t.cross(n).normalized()
        ring = []
        for s in range(segs):
            ang = 2.0 * math.pi * s / segs
            vpos = p + (n * math.cos(ang) + b * math.sin(ang)) * radius
            ring.append(bm.verts.new(vpos))
        rings.append(ring)

    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(segs):
            sn = (s + 1) % segs
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    bm.faces.new(tuple(reversed(rings[0])))
    bm.faces.new(tuple(rings[-1]))

    if flanges_at:
        for idx in flanges_at:
            if 0 <= idx < len(pts):
                p = pts[idx]
                t = (pts[min(len(pts) - 1, idx + 1)] - pts[max(0, idx - 1)]).normalized()
                up = Vector((0, 0, 1)) if abs(t.z) < 0.92 else Vector((1, 0, 0))
                n = t.cross(up).normalized()
                b = t.cross(n).normalized()
                r_out = radius * 1.48
                half_l = max(0.018, radius * 0.45)
                ring_a = [bm.verts.new(p - t * half_l + (n * math.cos(2 * math.pi * s / segs) + b * math.sin(2 * math.pi * s / segs)) * r_out) for s in range(segs)]
                ring_b = [bm.verts.new(p + t * half_l + (n * math.cos(2 * math.pi * s / segs) + b * math.sin(2 * math.pi * s / segs)) * r_out) for s in range(segs)]
                for s in range(segs):
                    sn = (s + 1) % segs
                    bm.faces.new((ring_a[s], ring_a[sn], ring_b[sn], ring_b[s]))
                bm.faces.new(tuple(reversed(ring_a)))
                bm.faces.new(tuple(ring_b))


def _add_valve_wheel(bm_red: bmesh.types.BMesh, bm_st: bmesh.types.BMesh, center_g: tuple[float, float, float], axis_g: tuple[float, float, float], r: float = 0.14) -> None:
    c = gpos(*center_g)
    ax = gpos(*axis_g).normalized()
    up = Vector((0, 0, 1)) if abs(ax.z) < 0.9 else Vector((1, 0, 0))
    u = ax.cross(up).normalized()
    v = ax.cross(u).normalized()
    _add_swept_tube(bm_st, [center_g, (center_g[0] + axis_g[0] * 0.08, center_g[1] + axis_g[1] * 0.08, center_g[2] + axis_g[2] * 0.08)], 0.018, segs=10)
    wc = c + ax * 0.08
    # Aro exterior de la válvula
    segs_m, segs_r = 18, 8
    rim_rings = []
    for i in range(segs_m):
        ang = 2.0 * math.pi * i / segs_m
        p = wc + (u * math.cos(ang) + v * math.sin(ang)) * r
        rad_dir = (u * math.cos(ang) + v * math.sin(ang))
        ring = []
        for s in range(segs_r):
            b_ang = 2.0 * math.pi * s / segs_r
            ring.append(bm_red.verts.new(p + (rad_dir * math.cos(b_ang) + ax * math.sin(b_ang)) * 0.014))
        rim_rings.append(ring)
    for i in range(segs_m):
        r0, r1 = rim_rings[i], rim_rings[(i + 1) % segs_m]
        for s in range(segs_r):
            sn = (s + 1) % segs_r
            bm_red.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    # Radios
    for k in range(4):
        ang = k * math.pi * 0.25
        d = u * math.cos(ang) + v * math.sin(ang)
        p1 = wc - d * r
        p2 = wc + d * r
        # Convert back to godot coords cleanly
        _add_swept_tube(bm_red, [(p1.x, p1.z, -p1.y), (p2.x, p2.z, -p2.y)], 0.009, segs=8)


def _create_sign_panel(
    name: str,
    col: bpy.types.Collection,
    mat_face: bpy.types.Material,
    mat_frame: bpy.types.Material,
    center_g: tuple[float, float, float],
    width: float,
    height: float,
    yaw_godot_deg: float,
) -> None:
    """Crea letrero industrial con marco metálico y cara plana UV exacta [0..1]^2."""
    rot_m = Matrix.Rotation(math.radians(yaw_godot_deg), 4, "Z")
    pos = gpos(*center_g)

    bm_fr = bmesh.new()
    res = bmesh.ops.create_cube(bm_fr, size=1.0, matrix=Matrix.Translation(pos) @ rot_m @ Matrix.Diagonal((width + 0.04, 0.022, height + 0.04, 1.0)))
    edges = list({e for v in res["verts"] for e in v.link_edges})
    bmesh.ops.bevel(bm_fr, geom=edges, offset=0.005, segments=2, affect="EDGES")
    _create_obj(f"{name}_Frame", col, mat_frame, bm_fr, uv_scale=1.0)

    # Cara frontal orientada hacia +Z Godot = -Y Blender cuando yaw=0
    bm_fc = bmesh.new()
    hw, hh = width * 0.5, height * 0.5
    off = -0.013
    corners = [
        Vector((-hw, off, -hh)),
        Vector((hw, off, -hh)),
        Vector((hw, off, hh)),
        Vector((-hw, off, hh)),
    ]
    verts = [bm_fc.verts.new(pos + (rot_m.to_3x3() @ c)) for c in corners]
    face = bm_fc.faces.new(verts)
    uv_layer = bm_fc.loops.layers.uv.verify()
    uvs = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]
    for loop, uv in zip(face.loops, uvs):
        loop[uv_layer].uv = uv
    me = bpy.data.meshes.new(f"{name}_Mesh")
    bm_fc.to_mesh(me)
    bm_fc.free()
    obj = bpy.data.objects.new(name, me)
    obj.data.materials.append(mat_face)
    col.objects.link(obj)


def _create_flat_uv_card(
    name: str,
    col: bpy.types.Collection,
    mat: bpy.types.Material,
    center_g: tuple[float, float, float],
    w: float,
    d: float,
    yaw_deg: float = 0.0,
) -> None:
    pos = gpos(*center_g)
    rot_m = Matrix.Rotation(math.radians(yaw_deg), 3, "Z")
    bm = bmesh.new()
    hw, hd = w * 0.5, d * 0.5
    corners = [
        Vector((-hw, -hd, 0.0)),
        Vector((hw, -hd, 0.0)),
        Vector((hw, hd, 0.0)),
        Vector((-hw, hd, 0.0)),
    ]
    verts = [bm.verts.new(pos + (rot_m @ c)) for c in corners]
    face = bm.faces.new(verts)
    uv_layer = bm.loops.layers.uv.verify()
    for loop, uv in zip(face.loops, [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]):
        loop[uv_layer].uv = uv
    me = bpy.data.meshes.new(f"{name}_Mesh")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(mat)
    col.objects.link(o)


def _import_cc0_prop_library() -> dict[str, list[bpy.types.Object]]:
    """Importa el catálogo CC0 de Poly Haven desde z3_visuals.glb sin descargar nada externo."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(Z3_SOURCE_GLB))
    bpy.context.view_layer.update()
    imported = [o for o in (set(bpy.data.objects) - before) if o.type == "MESH"]

    groups: dict[str, list[bpy.types.Object]] = {}
    prefixes = [
        "metal_office_desk",
        "drawer_cabinet",
        "worn_metal_rack",
        "cassette_player",
        "clipboard",
        "binder_notebook",
        "desk_lamp_arm_01",
        "television_02",
        "vintage_radio_transceiver",
        "utility_box_01",
        "utility_box_02",
        "power_box_01",
        "tool_cart",
        "small_oil_can_01",
        "water_manhole_cover",
        "industrial_wall_lamp",
        "mounted_fluorescent_lights",
    ]
    # Para instancias duplicadas (.001, .002) tomamos solo la primera instancia completa de cada prefijo
    for o in imported:
        lname = o.name.lower()
        # Ignorar objetos específicos de Z3 o duplicados .001+
        if ".00" in lname:
            continue
        matched = None
        for pf in sorted(prefixes, key=len, reverse=True):
            if lname.startswith(pf):
                matched = pf
                break
        if matched:
            # Hornear matriz global en vértices locales
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = Matrix.Identity(4)
            me = o.data
            for v in me.vertices:
                v.co = mw @ v.co
            groups.setdefault(matched, []).append(o)

    # Borrar objetos no seleccionados de z3_visuals.glb
    keep = {o for lst in groups.values() for o in lst}
    for o in list(set(bpy.data.objects) - before):
        if o not in keep:
            bpy.data.objects.remove(o, do_unlink=True)

    # Normalizar centro base de cada grupo a (0,0,0) en su bbox inferior y decimar >4k tris
    for pf, objs in groups.items():
        all_pts = [v.co for o in objs for v in o.data.vertices]
        min_x = min(p.x for p in all_pts)
        max_x = max(p.x for p in all_pts)
        min_y = min(p.y for p in all_pts)
        max_y = max(p.y for p in all_pts)
        min_z = min(p.z for p in all_pts)
        shift = Vector((-(min_x + max_x) * 0.5, -(min_y + max_y) * 0.5, -min_z))
        for o in objs:
            for v in o.data.vertices:
                v.co += shift
            tris = sum(max(1, len(p.vertices) - 2) for p in o.data.polygons)
            if tris > 4500:
                mod = o.modifiers.new("Decimate", "DECIMATE")
                mod.ratio = min(0.55, 3800.0 / float(tris))
                bpy.context.view_layer.objects.active = o
                bpy.ops.object.modifier_apply(modifier=mod.name)
            # Desactivar material con nombre heredado conflictivo si es vidrio/fluorescente para poder controlarlo desde Z0
            o.hide_viewport = True
            o.hide_render = True
    return groups


def _place_cc0_prop(
    lib: dict[str, list[bpy.types.Object]],
    col: bpy.types.Collection,
    pref: str,
    instance_name: str,
    pos_g: tuple[float, float, float],
    yaw_deg: float = 0.0,
    scale: float = 1.0,
    override_mat: bpy.types.Material | None = None,
    glass_mat_name: str | None = None,
    glass_override: bpy.types.Material | None = None,
) -> list[bpy.types.Object]:
    created = []
    pos = gpos(*pos_g)
    rot = Euler((0.0, 0.0, math.radians(yaw_deg)), "XYZ")
    for idx, src in enumerate(lib.get(pref, [])):
        dup = src.copy()
        dup.data = src.data.copy()
        dup.name = f"{instance_name}_{idx}" if len(lib[pref]) > 1 else instance_name
        dup.hide_viewport = False
        dup.hide_render = False
        dup.location = pos
        dup.rotation_euler = rot
        dup.scale = (scale, scale, scale)
        if override_mat is not None:
            for si in range(len(dup.data.materials)):
                mname = dup.data.materials[si].name if dup.data.materials[si] else ""
                if glass_mat_name and glass_mat_name in mname and glass_override:
                    dup.data.materials[si] = glass_override
                else:
                    dup.data.materials[si] = override_mat
        elif glass_mat_name and glass_override:
            for si in range(len(dup.data.materials)):
                mname = dup.data.materials[si].name if dup.data.materials[si] else ""
                if glass_mat_name in mname:
                    dup.data.materials[si] = glass_override
        col.objects.link(dup)
        created.append(dup)
    return created


def _build_door_leaf(name: str, col: bpy.types.Collection, mats: dict[str, bpy.types.Material], width: float = 1.60, height: float = 2.80) -> None:
    """Hoja blindada de puerta con bisel, mirilla y manija real con origen en (0,0,0) centrada en el vano."""
    bm_st = bmesh.new()
    bm_gl = bmesh.new()
    # Hoja principal acero encofrado
    _add_beveled_box(bm_st, (0.0, height * 0.5, 0.0), (width - 0.04, height - 0.04, 0.075), bevel=0.008)
    # Travesaños de refuerzo
    for ry in (0.18, 1.28, height - 0.18):
        _add_beveled_box(bm_st, (0.0, ry, 0.0), (width - 0.08, 0.14, 0.098), bevel=0.006)
    # Rejilla inferior de ventilación
    for gx in (-0.42, -0.21, 0.0, 0.21, 0.42):
        _add_beveled_box(bm_st, (gx, 0.56, 0.0), (0.14, 0.34, 0.088), bevel=0.004)
    # Mirilla blindada vertical y marco
    _add_beveled_box(bm_st, (0.0, 1.72, 0.0), (0.34, 0.48, 0.105), bevel=0.008)
    _add_beveled_box(bm_gl, (0.0, 1.72, 0.0), (0.24, 0.38, 0.112), bevel=0.003)
    # Barra antipánico / manija ambos lados
    for sgn in (-1.0, 1.0):
        _add_beveled_box(bm_st, (0.48, 1.10, sgn * 0.068), (0.22, 0.045, 0.045), bevel=0.005)
        _add_beveled_box(bm_st, (0.56, 1.10, sgn * 0.045), (0.05, 0.12, 0.025), bevel=0.004)

    leaf_st = _create_obj(name, col, mats["mat_z0_steel_dark"], bm_st, uv_scale=0.6)
    leaf_gl = _create_obj(f"{name}_Glass", col, mats["mat_z0_door_glass"], bm_gl, uv_scale=1.0)
    leaf_gl.parent = leaf_st


def build_z0() -> None:
    col = reset_empty_scene()
    mats = load_z0_materials()
    lib = _import_cc0_prop_library()

    bm_floor = bmesh.new()
    bm_wall = bmesh.new()
    bm_dado = bmesh.new()
    bm_ceil = bmesh.new()
    bm_steel = bmesh.new()
    bm_beam = bmesh.new()
    bm_galv = bmesh.new()
    bm_dia = bmesh.new()
    bm_pipe = bmesh.new()
    bm_red = bmesh.new()
    bm_cab = bmesh.new()
    bm_haz = bmesh.new()
    bm_pud = bmesh.new()

    # =========================================================================
    # 1. SUELO MODULAR 2x2m + ZANJA DRENAJE + UMBRALES DIAMOND PLATE + CHARCOS
    # =========================================================================
    for ix in range(6):
        cx = 1.0 + ix * 2.0
        for iz in range(5):
            z0_s = -iz * 2.0
            z1_s = max(-9.0, -(iz + 1) * 2.0)
            cz = (z0_s + z1_s) * 0.5
            dz = abs(z1_s - z0_s)
            _add_beveled_box(bm_floor, (cx, -0.06, cz), (1.988, 0.12, dz - 0.012), bevel=0.006, segments=2)

    # Rejillas antideslizantes en umbrales de puertas y compuerta norte
    _add_beveled_box(bm_dia, (6.0, 0.004, -0.22), (1.80, 0.012, 0.44), bevel=0.004)
    _add_beveled_box(bm_dia, (11.78, 0.004, -4.0), (0.44, 0.012, 1.80), bevel=0.004)
    _add_beveled_box(bm_dia, (6.0, 0.004, -8.72), (2.20, 0.012, 0.52), bevel=0.004)
    # Canaleta de drenaje frente a compuerta norte
    _add_beveled_box(bm_dia, (6.0, 0.003, -7.85), (5.20, 0.010, 0.28), bevel=0.003)
    # Franjas de peligro desgastadas en suelo frente a compuertas
    _add_beveled_box(bm_haz, (6.0, 0.005, -8.38), (2.30, 0.006, 0.16), bevel=0.002)
    _add_beveled_box(bm_haz, (6.0, 0.005, -0.50), (1.75, 0.006, 0.12), bevel=0.002)
    _add_beveled_box(bm_haz, (11.48, 0.005, -4.0), (0.12, 0.006, 1.75), bevel=0.002)

    # Decales de charcos / condensación subterránea (Y = 0.004..0.006, sin superposición)
    for idx_p, (px, pz, pw, pd, yaw_p) in enumerate([
        (6.15, -7.10, 2.2, 1.6, 12.0),
        (10.65, -4.15, 1.9, 1.5, -24.0),
        (5.45, -1.65, 2.1, 1.7, 38.0),
        (2.80, -6.20, 1.6, 1.4, -15.0),
    ]):
        _create_flat_uv_card(f"Z0_PuddleDecal_{idx_p}", col, mats["mat_z0_wet_puddle"], (px, 0.006, pz), pw, pd, yaw_deg=yaw_p)

    # Registro alcantarilla de fundición CC0 en suelo
    _place_cc0_prop(lib, col, "water_manhole_cover", "Z0_FloorManhole", (7.85, 0.002, -5.60), yaw_deg=15.0, scale=0.95)

    # =========================================================================
    # 2. MUROS DE HORMIGÓN ENCOFRADO + ZÓCALOS + PILASTRAS + VIGAS DE TECHO
    # =========================================================================
    # Muro Norte (Z=-9.0, 0..12)
    _add_beveled_box(bm_wall, (6.0, 1.80, -9.12), (12.2, 3.60, 0.24), bevel=0.01)
    # Muro Oeste (X=0.0, 0..-9.0)
    _add_beveled_box(bm_wall, (-0.12, 1.80, -4.50), (0.24, 3.60, 9.20), bevel=0.01)
    # Muro Sur (X:0..5.2 y 6.8..12.0 + Dintel 5.2..6.8)
    _add_beveled_box(bm_wall, (2.60, 1.80, 0.12), (5.20, 3.60, 0.24), bevel=0.01)
    _add_beveled_box(bm_wall, (9.40, 1.80, 0.12), (5.20, 3.60, 0.24), bevel=0.01)
    _add_beveled_box(bm_wall, (6.00, 3.20, 0.12), (1.60, 0.80, 0.24), bevel=0.01)
    # Muro Este (Z:0..-3.2 y -4.8..-9.0 + Dintel -3.2..-4.8)
    _add_beveled_box(bm_wall, (12.12, 1.80, -1.60), (0.24, 3.60, 3.20), bevel=0.01)
    _add_beveled_box(bm_wall, (12.12, 1.80, -6.90), (0.24, 3.60, 4.20), bevel=0.01)
    _add_beveled_box(bm_wall, (12.12, 3.20, -4.00), (0.24, 0.80, 1.60), bevel=0.01)

    # Losa superior artesonada en bovedillas
    _add_beveled_box(bm_ceil, (6.0, 3.66, -4.50), (12.2, 0.14, 9.20), bevel=0.008)
    for cz in (-0.85, -3.05, -5.95, -8.15):
        _add_beveled_box(bm_ceil, (6.0, 3.55, cz), (11.6, 0.10, 1.25), bevel=0.012)

    # Zócalo continuo húmedo y banda de protección (respetando exactamente vanos de puerta)
    # Norte
    _add_beveled_box(bm_dado, (2.30, 0.14, -8.96), (4.60, 0.28, 0.08), bevel=0.012)
    _add_beveled_box(bm_dado, (9.70, 0.14, -8.96), (4.60, 0.28, 0.08), bevel=0.012)
    # Oeste
    _add_beveled_box(bm_dado, (0.04, 0.14, -4.50), (0.08, 0.28, 8.80), bevel=0.012)
    # Sur
    _add_beveled_box(bm_dado, (2.50, 0.14, -0.04), (5.00, 0.28, 0.08), bevel=0.012)
    _add_beveled_box(bm_dado, (9.50, 0.14, -0.04), (5.00, 0.28, 0.08), bevel=0.012)
    # Este
    _add_beveled_box(bm_dado, (11.96, 0.14, -1.50), (0.08, 0.28, 3.00), bevel=0.012)
    _add_beveled_box(bm_dado, (11.96, 0.14, -6.95), (0.08, 0.28, 4.10), bevel=0.012)

    # Pilastras estructurales de hormigón con cantoneras de acero protectoras
    pilasters = [
        (0.08, -0.08, 0.28, 0.28),
        (11.92, -0.08, 0.28, 0.28),
        (0.08, -8.92, 0.28, 0.28),
        (11.92, -8.92, 0.28, 0.28),
        (3.60, -8.92, 0.34, 0.16),
        (8.40, -8.92, 0.34, 0.16),
        (3.60, -0.08, 0.34, 0.16),
        (8.40, -0.08, 0.34, 0.16),
        (0.08, -2.50, 0.16, 0.34),
        (0.08, -6.50, 0.16, 0.34),
        (11.92, -2.50, 0.16, 0.34),
        (11.92, -6.50, 0.16, 0.34),
    ]
    for px, pz, pw, pd in pilasters:
        _add_beveled_box(bm_dado, (px, 1.78, pz), (pw, 3.56, pd), bevel=0.010)
        _add_beveled_box(bm_steel, (px, 0.65, pz), (pw + 0.025, 1.30, pd + 0.025), bevel=0.005)
        _add_beveled_box(bm_steel, (px, 3.42, pz), (pw + 0.04, 0.22, pd + 0.04), bevel=0.006)

    # Vigas en I de acero estructural en techo (Y = 3.28..3.58)
    for bz in (-1.65, -4.50, -7.35):
        _add_beveled_box(bm_beam, (6.0, 3.52, bz), (11.88, 0.06, 0.22), bevel=0.004)
        _add_beveled_box(bm_beam, (6.0, 3.40, bz), (11.88, 0.22, 0.05), bevel=0.003)
        _add_beveled_box(bm_beam, (6.0, 3.29, bz), (11.88, 0.05, 0.22), bevel=0.004)

    # =========================================================================
    # 3. COMPUERTA ESTANCA NORTE (`PressureSeal` en (6.0, 0, -9.0)) + SEÑALÉTICA EGS
    # =========================================================================
    # Marco blindado de entrada subterránea (-25m)
    _add_beveled_box(bm_steel, (4.86, 1.44, -8.90), (0.28, 2.88, 0.20), bevel=0.015)
    _add_beveled_box(bm_steel, (7.14, 1.44, -8.90), (0.28, 2.88, 0.20), bevel=0.015)
    _add_beveled_box(bm_steel, (6.00, 2.84, -8.88), (2.56, 0.34, 0.24), bevel=0.016)
    # Dos hojas estancas selladas y bisagras hidráulicas
    for sx in (5.46, 6.54):
        _add_beveled_box(bm_beam, (sx, 1.36, -8.95), (1.02, 2.66, 0.12), bevel=0.012)
        for ry in (0.45, 1.15, 1.95, 2.45):
            _add_beveled_box(bm_steel, (sx, ry, -8.89), (0.94, 0.09, 0.06), bevel=0.006)
    # Barra central vertical + volante de cierre hermético
    _add_beveled_box(bm_steel, (6.00, 1.36, -8.87), (0.12, 2.58, 0.09), bevel=0.008)
    _add_valve_wheel(bm_red, bm_steel, (6.00, 1.24, -8.78), (0.0, 0.0, 1.0), r=0.19)
    # Pistones hidráulicos superiores
    _add_swept_tube(bm_galv, [(5.1, 2.62, -8.82), (5.75, 2.62, -8.82)], 0.032, segs=12, flanges_at=[0, 1])
    _add_swept_tube(bm_galv, [(6.9, 2.62, -8.82), (6.25, 2.62, -8.82)], 0.032, segs=12, flanges_at=[0, 1])

    # Rótulos oficiales EREBUS GRID SYSTEMS en Z0 (libres de vigas y bandejas aéreas)
    _create_sign_panel("Z0_Sign_ErebusMain", col, mats["mat_sign_z0_erebus_main"], mats["mat_z0_steel_dark"], (6.00, 2.74, -8.72), 2.15, 0.48, 0.0)
    _create_sign_panel("Z0_Sign_HazardHV", col, mats["mat_sign_z0_hazard_hv"], mats["mat_z0_steel_dark"], (4.35, 1.62, -8.96), 0.56, 0.36, 0.0)
    _create_sign_panel("Z0_Sign_SectorZ1", col, mats["mat_sign_z0_sector_z1"], mats["mat_z0_steel_dark"], (6.00, 3.16, -0.16), 1.56, 0.40, 180.0)
    _create_sign_panel("Z0_Sign_SectorZ5NE", col, mats["mat_sign_z0_sector_z5ne"], mats["mat_z0_steel_dark"], (11.83, 3.07, -4.00), 1.42, 0.30, -90.0)
    _create_sign_panel("Z0_Sign_FieldMap", col, mats["mat_sign_z0_field_map"], mats["mat_z0_steel_dark"], (10.40, 1.76, -8.96), 0.96, 0.24, 0.0)

    # Marcos de acero para puertas funcionales Sur (MainEntranceDoor) y Este (TunnelReceptionDoor)
    # Mantiene vano libre exacto 1.60 x 2.80 m (X:5.2..6.8 Sur; Z:-3.2..-4.8 Este)
    _add_beveled_box(bm_steel, (5.12, 1.42, 0.0), (0.16, 2.84, 0.34), bevel=0.008)
    _add_beveled_box(bm_steel, (6.88, 1.42, 0.0), (0.16, 2.84, 0.34), bevel=0.008)
    _add_beveled_box(bm_steel, (6.00, 2.86, 0.0), (1.92, 0.14, 0.36), bevel=0.008)

    _add_beveled_box(bm_steel, (12.00, 1.42, -3.12), (0.34, 2.84, 0.16), bevel=0.008)
    _add_beveled_box(bm_steel, (12.00, 1.42, -4.88), (0.34, 2.84, 0.16), bevel=0.008)
    _add_beveled_box(bm_steel, (12.00, 2.86, -4.00), (0.36, 0.14, 1.92), bevel=0.008)

    # Bastidor industrial muro alrededor de FieldMap (10.4, 1.25, -8.9) y conducto lateral despejando el rótulo
    _add_beveled_box(bm_steel, (10.40, 1.25, -8.97), (0.94, 0.72, 0.05), bevel=0.006)
    _add_swept_tube(bm_galv, [(10.96, 1.25, -8.95), (10.96, 3.12, -8.95)], 0.015, segs=10)

    # =========================================================================
    # 4. BANDEJAS PORTACABLES, DUCTOS HVAC Y TUBERÍAS VERDES CON BRIDAS/VÁLVULAS
    # =========================================================================
    # Bandejas portacables aéreas perforadas (Y = 3.04 m, terminan limpias ante rótulos) + tirantes de techo
    for tz_st, tz_en, tx in [(-8.45, -0.45, 4.80), (-8.45, -0.45, 7.20)]:
        cz = (tz_st + tz_en) * 0.5
        dz = abs(tz_en - tz_st)
        _add_beveled_box(bm_galv, (tx, 3.04, cz), (0.34, 0.05, dz), bevel=0.004)
        for rz in (-8.2, -6.2, -4.2, -2.2, -0.8):
            _add_beveled_box(bm_galv, (tx, 3.065, rz), (0.38, 0.03, 0.05), bevel=0.002)
            _add_swept_tube(bm_galv, [(tx - 0.15, 3.07, rz), (tx - 0.15, 3.60, rz)], 0.008, segs=8)
            _add_swept_tube(bm_galv, [(tx + 0.15, 3.07, rz), (tx + 0.15, 3.60, rz)], 0.008, segs=8)

    # Bandeja derivación Este desplazada a Z=-2.45 (encima de pilastra/caja E1, sin cruzar la visual de Z0_Sign_SectorZ5NE)
    _add_beveled_box(bm_galv, (9.50, 3.04, -2.45), (4.40, 0.05, 0.30), bevel=0.004)
    # Haces curvos reales de cables eléctricos en bandejas y bajantes hacia controles de puerta
    _add_swept_tube(bm_cab, [(4.75, 3.08, -8.45), (4.75, 3.08, -5.0), (4.82, 3.08, -2.0), (4.82, 3.08, -0.45)], 0.032, segs=12)
    _add_swept_tube(bm_cab, [(4.86, 3.08, -8.45), (4.86, 3.08, -5.5), (4.90, 3.08, -1.8), (4.90, 3.08, -0.45)], 0.025, segs=12)
    _add_swept_tube(bm_cab, [(7.15, 3.08, -8.45), (7.15, 3.08, -2.45), (9.40, 3.08, -2.45), (11.65, 3.08, -2.45)], 0.030, segs=12)
    _add_swept_tube(bm_cab, [(7.25, 3.08, -8.45), (7.25, 3.08, -0.45), (6.93, 2.55, -0.14), (6.93, 1.30, -0.14)], 0.018, segs=10)

    # Ducto HVAC galvanizado E-W en techo (Z = -6.0, Y = 3.22)
    _add_beveled_box(bm_galv, (6.00, 3.22, -6.00), (11.6, 0.36, 0.56), bevel=0.012)
    for fx in (1.5, 4.0, 6.5, 9.0, 11.2):
        _add_beveled_box(bm_steel, (fx, 3.22, -6.00), (0.04, 0.40, 0.60), bevel=0.004)

    # Tuberías verde pizarra sobre nivel de rótulos (Y = 3.44 m en pared Sur para no cruzar Z0_Sign_SectorZ1)
    pipe1 = [(0.16, 1.48, -6.8), (0.16, 2.75, -6.8), (0.16, 3.42, -6.65), (0.16, 3.42, -0.30), (1.8, 3.44, -0.14), (11.75, 3.44, -0.14)]
    pipe2 = [(0.18, 0.25, -7.2), (0.18, 2.90, -7.2), (0.18, 3.28, -7.05), (0.18, 3.28, -8.78), (9.2, 3.28, -8.82), (9.2, 1.48, -8.82), (9.2, 0.22, -8.82)]
    _add_swept_tube(bm_pipe, pipe1, 0.068, segs=16, flanges_at=[1, 3, 4])
    _add_swept_tube(bm_pipe, pipe2, 0.054, segs=16, flanges_at=[1, 3, 5])
    _add_valve_wheel(bm_red, bm_steel, (0.20, 1.48, -6.80), (1.0, 0.0, 0.0), r=0.14)
    _add_valve_wheel(bm_red, bm_steel, (9.20, 1.48, -8.76), (0.0, 0.0, 1.0), r=0.14)

    # =========================================================================
    # 5. PROPS CC0 POLY HAVEN Y MOBILIARIO EN Z0 (RESPETANDO COLISIONES BD-056)
    # =========================================================================
    # A. Mostrador/Escritorio de Recepción en huella exacta `(1.9, 0..0.90, -3.5)` (2.2 x 1.0 m)
    _add_beveled_box(bm_beam, (1.90, 0.42, -3.50), (2.16, 0.84, 0.94), bevel=0.012)
    _add_beveled_box(bm_steel, (1.90, 0.87, -3.50), (2.20, 0.06, 1.00), bevel=0.008)
    _place_cc0_prop(lib, col, "cassette_player", "Z0_ArchiveRecorder_CC0", (2.50, 0.905, -3.70), yaw_deg=-90.0, scale=1.0)
    _place_cc0_prop(lib, col, "television_02", "Z0_ReceptionCRT_CC0", (1.28, 0.905, -3.65), yaw_deg=145.0, scale=0.82)
    _place_cc0_prop(lib, col, "vintage_radio_transceiver", "Z0_DispatchTransceiver_CC0", (1.92, 0.905, -3.72), yaw_deg=172.0, scale=0.72)
    _place_cc0_prop(lib, col, "desk_lamp_arm_01", "Z0_DeskLamp_CC0", (2.68, 0.905, -3.22), yaw_deg=-130.0, scale=0.95)
    _place_cc0_prop(lib, col, "clipboard", "Z0_Clipboard_CC0", (2.18, 0.904, -3.22), yaw_deg=24.0, scale=1.0)
    _place_cc0_prop(lib, col, "binder_notebook", "Z0_Binder_CC0", (1.60, 0.904, -3.24), yaw_deg=-12.0, scale=1.0)
    _create_flat_uv_card("Z0_DocForm_EGS", col, mats["mat_z0_prop_doc_form"], (2.18, 0.916, -3.22), 0.21, 0.28, yaw_deg=24.0)
    _create_flat_uv_card("Z0_IdBadge_Daniel", col, mats["mat_z0_prop_id_badge"], (2.48, 0.907, -3.18), 0.075, 0.115, yaw_deg=-35.0)

    # B. Mobiliario en perímetro Oeste (pegado al muro X=0..0.55 para conservar rutas y navmesh BD-056)
    _place_cc0_prop(lib, col, "drawer_cabinet", "Z0_WestCabinet_01", (0.34, 0.0, -1.35), yaw_deg=90.0, scale=1.0)
    _place_cc0_prop(lib, col, "drawer_cabinet", "Z0_WestCabinet_02", (0.34, 0.0, -2.05), yaw_deg=90.0, scale=1.0)
    _place_cc0_prop(lib, col, "worn_metal_rack", "Z0_WestRack_01", (0.36, 0.0, -5.60), yaw_deg=90.0, scale=0.95)
    _place_cc0_prop(lib, col, "small_oil_can_01", "Z0_RackOilCan_01", (0.36, 0.92, -5.45), yaw_deg=35.0, scale=1.0)
    _place_cc0_prop(lib, col, "tool_cart", "Z0_NWToolCart_CC0", (0.72, 0.0, -8.38), yaw_deg=180.0, scale=0.92)
    _place_cc0_prop(lib, col, "power_box_01", "Z0_WallPowerBox_W", (0.14, 1.30, -7.75), yaw_deg=90.0, scale=0.90)
    _place_cc0_prop(lib, col, "utility_box_01", "Z0_WallUtilBox_E1", (11.90, 1.38, -2.10), yaw_deg=-90.0, scale=0.95)
    _place_cc0_prop(lib, col, "utility_box_02", "Z0_WallUtilBox_N1", (2.65, 1.42, -8.90), yaw_deg=0.0, scale=0.95)

    # C. 4 Plafones fluorescentes de techo (conmutables Apagón/Energía vía `Fluo_Tube_1..4`)
    for i, (fx, fz, fyaw) in enumerate([
        (3.20, -2.60, 0.0),
        (8.80, -2.60, 0.0),
        (3.20, -6.40, 0.0),
        (8.80, -6.40, 0.0),
    ], start=1):
        _place_cc0_prop(lib, col, "mounted_fluorescent_lights", f"FluoFixture_{i}", (fx, 3.44, fz), yaw_deg=fyaw, scale=1.0)
        _add_swept_tube(bm_galv, [(fx - 0.45, 3.50, fz), (fx - 0.45, 3.60, fz)], 0.008, segs=8)
        _add_swept_tube(bm_galv, [(fx + 0.45, 3.50, fz), (fx + 0.45, 3.60, fz)], 0.008, segs=8)
        # Barra de tubo emisivo dedicada para conmutar material sin afectar otros metales
        bm_t = bmesh.new()
        _add_beveled_box(bm_t, (fx, 3.44, fz), (1.12, 0.032, 0.09), bevel=0.004)
        _create_obj(f"Fluo_Tube_{i}", col, mats["mat_z0_fluo_tube"], bm_t, uv_scale=1.0)

    # D. 4 Apliques de emergencia enjaulados con vidrio ámbar (#D98A2B) flanqueando portales sin tapar letreros
    for idx_b, (bx, by, bz, byaw) in enumerate([
        (4.55, 2.52, -8.88, 0.0),
        (7.45, 2.52, -8.88, 0.0),
        (4.76, 2.52, -0.14, 180.0),
        (11.86, 2.52, -2.78, -90.0),
    ], start=1):
        _place_cc0_prop(lib, col, "industrial_wall_lamp", f"EmergencyBulkhead_{idx_b}", (bx, by, bz), yaw_deg=byaw, scale=0.95, glass_mat_name="glass", glass_override=mats["mat_z0_emergency_glass"])

    # =========================================================================
    # 6. VOLCADO FINAL DE MALLAS ARQUITECTÓNICAS + HOJAS DE PUERTA
    # =========================================================================
    _create_obj("Z0_FloorSlabs", col, mats["mat_z0_concrete_floor"], bm_floor, uv_scale=0.5)
    _create_obj("Z0_ConcreteWalls", col, mats["mat_z0_concrete_wall"], bm_wall, uv_scale=0.5)
    _create_obj("Z0_ConcreteDadoPilasters", col, mats["mat_z0_concrete_dado"], bm_dado, uv_scale=0.5)
    _create_obj("Z0_CeilingCoffered", col, mats["mat_z0_concrete_ceiling"], bm_ceil, uv_scale=0.5)
    _create_obj("Z0_SteelFramesAndBulkhead", col, mats["mat_z0_steel_dark"], bm_steel, uv_scale=0.7)
    _create_obj("Z0_SteelBeamsDesk", col, mats["mat_z0_steel_beam"], bm_beam, uv_scale=0.6)
    _create_obj("Z0_GalvTraysHVAC", col, mats["mat_z0_galvanized"], bm_galv, uv_scale=0.8)
    _create_obj("Z0_DiamondThresholds", col, mats["mat_z0_diamond_plate"], bm_dia, uv_scale=1.0)
    _create_obj("Z0_PipesGreen", col, mats["mat_z0_pipe_green"], bm_pipe, uv_scale=0.8, smooth=True)
    _create_obj("Z0_ValveWheels", col, mats["mat_z0_valve_red"], bm_red, uv_scale=1.0, smooth=True)
    _create_obj("Z0_PowerCables", col, mats["mat_z0_rubber_cable"], bm_cab, uv_scale=1.0, smooth=True)
    _create_obj("Z0_HazardStripes", col, mats["mat_z0_hazard_chevron"], bm_haz, uv_scale=1.2)

    _build_door_leaf("Door_South_Leaf", col, mats, width=1.60, height=2.80)
    _build_door_leaf("Door_East_Leaf", col, mats, width=1.60, height=2.80)

    ART_SRC.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(ART_SRC / "z0_architecture_master.blend"))
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    export_godot_glb(str(OUT_GLB), pack_textures=False, export_materials="EXPORT", export_image_format="NONE", export_animations=False)
    total_tris = sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in col.objects if o.type == "MESH")
    print(f"BD058_Z0_ARCHITECTURE_EXPORTED {OUT_GLB} total_tris={total_tris}")


if __name__ == "__main__":
    build_z0()
