#!/usr/bin/env python3
"""
BD-058 — Generador de Texturas PBR y Materiales .tres compartidos para Z0 (The Grid).
Reutiliza CC0 ya verificados en BD-049/BD-056 y genera los materiales propios BD-058
(señalética EGS, chevrones industriales, hormigón húmedo/charcos SSR, tuberías y puertas).
"""

from __future__ import annotations

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parents[2]
TEX_DIR = REPO_ROOT / "assets/textures/bd058"
TEX_SIGN_DIR = TEX_DIR / "branding"
MAT_DIR = REPO_ROOT / "assets/materials/bd058"
CONCRETE_034_ORM = REPO_ROOT / "assets/textures/bd049/mat_concrete_034_orm.png"


def _pack_orm(ao: np.ndarray, rough: np.ndarray, metal: np.ndarray) -> Image.Image:
    orm = np.stack([ao, rough, metal], axis=-1)
    return Image.fromarray(np.clip(orm * 255.0, 0.0, 255.0).astype(np.uint8), "RGB")


def _height_to_normal(height: np.ndarray, strength: float = 2.2) -> Image.Image:
    gx = np.gradient(height, axis=1) * strength
    gy = np.gradient(height, axis=0) * strength
    nz = np.ones_like(gx)
    nlen = np.sqrt(gx * gx + gy * gy + nz * nz)
    nx = (-gx / nlen) * 0.5 + 0.5
    ny = (gy / nlen) * 0.5 + 0.5
    nzz = (nz / nlen) * 0.5 + 0.5
    arr = np.stack([nx, ny, nzz], axis=-1)
    return Image.fromarray(np.clip(arr * 255.0, 0.0, 255.0).astype(np.uint8), "RGB")


def _fbm(size: int, seed: int, octaves: list[tuple[int, float]]) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    w_sum = 0.0
    for grid, weight in octaves:
        base = rng.random((grid, grid), dtype=np.float32)
        up = np.asarray(
            Image.fromarray(np.clip(base * 255.0, 0, 255).astype(np.uint8)).resize((size, size), Image.Resampling.BICUBIC),
            dtype=np.float32,
        ) / 255.0
        acc += up * weight
        w_sum += weight
    return acc / max(1e-6, w_sum)


def _save_triplet(prefix: Path, alb: Image.Image, nor: Image.Image, orm: Image.Image) -> None:
    prefix.parent.mkdir(parents=True, exist_ok=True)
    alb.save(prefix.with_name(f"{prefix.name}_albedo.png"), optimize=True)
    nor.save(prefix.with_name(f"{prefix.name}_normal.png"), optimize=True)
    orm.save(prefix.with_name(f"{prefix.name}_orm.png"), optimize=True)


def generate_textures() -> None:
    TEX_DIR.mkdir(parents=True, exist_ok=True)
    sz = 1024

    # 1. Acero verde pizarra para tuberías y bastidores (Pintura industrial desgastada)
    n_pipe = _fbm(sz, 101, [(8, 0.35), (32, 0.35), (128, 0.30)])
    chip = np.clip((n_pipe - 0.62) * 3.5, 0.0, 1.0)
    col_pipe = np.zeros((sz, sz, 3), dtype=np.float32)
    col_pipe[:, :, 0] = 46.0 + n_pipe * 16.0
    col_pipe[:, :, 1] = 69.0 + n_pipe * 20.0
    col_pipe[:, :, 2] = 63.0 + n_pipe * 16.0
    rust = np.array([96.0, 52.0, 32.0], dtype=np.float32)
    col_pipe = col_pipe * (1.0 - chip[:, :, None] * 0.7) + rust * (chip[:, :, None] * 0.7)
    _save_triplet(
        TEX_DIR / "mat_z0_pipe_green",
        Image.fromarray(np.clip(col_pipe, 0, 255).astype(np.uint8), "RGB"),
        _height_to_normal(n_pipe - chip * 0.35, 2.0),
        _pack_orm(np.clip(0.78 + n_pipe * 0.22 - chip * 0.2, 0.4, 1.0), np.clip(0.42 + chip * 0.44, 0.28, 0.92), np.clip(0.45 - chip * 0.35, 0.05, 0.70)),
    )

    # 2. Franja de seguridad industrial desgastada (chevrones amarillos/negros de umbral)
    ch = Image.new("RGB", (sz, sz), (24, 26, 28))
    cd = ImageDraw.Draw(ch)
    for k in range(-6, 18):
        x0 = k * 128
        cd.polygon([(x0, 0), (x0 + 64, 0), (x0 - 256 + 64, sz), (x0 - 256, sz)], fill=(196, 134, 34))
    n_ch = _fbm(sz, 202, [(16, 0.4), (64, 0.35), (256, 0.25)])
    scuff = np.clip((n_ch - 0.56) * 2.8, 0.0, 1.0)
    arr_ch = np.asarray(ch, dtype=np.float32) * (0.68 + n_ch[:, :, None] * 0.35)
    arr_ch = arr_ch * (1.0 - scuff[:, :, None] * 0.65) + np.array([42.0, 44.0, 46.0]) * (scuff[:, :, None] * 0.65)
    _save_triplet(
        TEX_DIR / "mat_z0_hazard_chevron",
        Image.fromarray(np.clip(arr_ch, 0, 255).astype(np.uint8), "RGB"),
        _height_to_normal(n_ch - scuff * 0.4, 2.0),
        _pack_orm(np.clip(0.85 - scuff * 0.25, 0.4, 1.0), np.clip(0.48 + scuff * 0.38, 0.35, 0.92), np.clip(0.18 + scuff * 0.45, 0.08, 0.75)),
    )

    # 3. Charco / condensación subterránea para decales de suelo SSR (con canal alpha suave)
    n_pud = _fbm(sz, 303, [(4, 0.55), (12, 0.30), (48, 0.15)])
    yy, xx = np.mgrid[0:sz, 0:sz].astype(np.float32) / float(sz)
    rad = np.sqrt((xx - 0.5) ** 2 + (yy - 0.5) ** 2) * 2.0
    mask = np.clip((1.0 - rad + (n_pud - 0.5) * 0.42) * 2.6, 0.0, 1.0)
    pud_rgba = np.zeros((sz, sz, 4), dtype=np.uint8)
    pud_rgba[:, :, 0] = 28
    pud_rgba[:, :, 1] = 35
    pud_rgba[:, :, 2] = 37
    pud_rgba[:, :, 3] = np.clip(mask * 215.0, 0, 255).astype(np.uint8)
    Image.fromarray(pud_rgba, "RGBA").save(TEX_DIR / "mat_z0_wet_puddle_albedo.png", optimize=True)
    _height_to_normal(n_pud * 0.18, 0.9).save(TEX_DIR / "mat_z0_wet_puddle_normal.png", optimize=True)
    _pack_orm(np.ones_like(n_pud) * 0.92, np.ones_like(n_pud) * 0.07, np.ones_like(n_pud) * 0.05).save(TEX_DIR / "mat_z0_wet_puddle_orm.png", optimize=True)


def _write_tres(
    name: str,
    alb_res: str,
    nor_res: str | None = None,
    orm_res: str | None = None,
    albedo_tint: tuple[float, float, float, float] = (1.0, 1.0, 1.0, 1.0),
    metallic: float = 0.0,
    roughness: float = 1.0,
    metallic_specular: float = 0.50,
    normal_scale: float = 1.0,
    ao_affect: float = 0.65,
    uv_scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
    triplanar: bool = False,
    transparency_alpha: bool = False,
    emission_color: tuple[float, float, float] | None = None,
    emission_energy: float = 0.0,
) -> None:
    MAT_DIR.mkdir(parents=True, exist_ok=True)
    exts = [f'[ext_resource type="Texture2D" path="{alb_res}" id="1_alb"]']
    idx = 2
    nor_id = None
    orm_id = None
    if nor_res:
        nor_id = f"{idx}_nor"
        exts.append(f'[ext_resource type="Texture2D" path="{nor_res}" id="{nor_id}"]')
        idx += 1
    if orm_res:
        orm_id = f"{idx}_orm"
        exts.append(f'[ext_resource type="Texture2D" path="{orm_res}" id="{orm_id}"]')

    lines = [
        "[gd_resource type=\"StandardMaterial3D\" format=3]",
        "",
        *exts,
        "",
        "[resource]",
        f'resource_name = "{name}"',
        f"albedo_color = Color({albedo_tint[0]:.3f}, {albedo_tint[1]:.3f}, {albedo_tint[2]:.3f}, {albedo_tint[3]:.3f})",
        'albedo_texture = ExtResource("1_alb")',
        f"metallic = {metallic:.3f}",
        f"roughness = {roughness:.3f}",
        f"metallic_specular = {metallic_specular:.3f}",
    ]
    if orm_id:
        lines.extend([
            f'metallic_texture = ExtResource("{orm_id}")',
            "metallic_texture_channel = 2",
            f'roughness_texture = ExtResource("{orm_id}")',
            "roughness_texture_channel = 1",
            "ao_enabled = true",
            f'ao_texture = ExtResource("{orm_id}")',
            "ao_texture_channel = 0",
            f"ao_light_affect = {ao_affect:.2f}",
        ])
    if nor_id:
        lines.extend([
            "normal_enabled = true",
            f"normal_scale = {normal_scale:.2f}",
            f'normal_texture = ExtResource("{nor_id}")',
        ])
    if uv_scale != (1.0, 1.0, 1.0):
        lines.append(f"uv1_scale = Vector3({uv_scale[0]:.2f}, {uv_scale[1]:.2f}, {uv_scale[2]:.2f})")
    if triplanar:
        lines.append("uv1_triplanar = true")
        lines.append("uv1_world_triplanar = false")
    if transparency_alpha:
        lines.append("transparency = 1")
    if emission_color is not None:
        lines.extend([
            "emission_enabled = true",
            f"emission = Color({emission_color[0]:.3f}, {emission_color[1]:.3f}, {emission_color[2]:.3f}, 1.0)",
            f"emission_energy_multiplier = {emission_energy:.2f}",
        ])
    (MAT_DIR / f"{name}.tres").write_text("\n".join(lines) + "\n", encoding="utf-8")


def _write_flat_tres(
    name: str,
    albedo: tuple[float, float, float, float],
    metallic: float = 0.2,
    roughness: float = 0.65,
    metallic_specular: float = 0.50,
    emission: tuple[float, float, float] | None = None,
    emission_energy: float = 0.0,
) -> None:
    MAT_DIR.mkdir(parents=True, exist_ok=True)
    lines = [
        '[gd_resource type="StandardMaterial3D" format=3]',
        "",
        "[resource]",
        f'resource_name = "{name}"',
        f"albedo_color = Color({albedo[0]:.3f}, {albedo[1]:.3f}, {albedo[2]:.3f}, {albedo[3]:.3f})",
        f"metallic = {metallic:.3f}",
        f"roughness = {roughness:.3f}",
        f"metallic_specular = {metallic_specular:.3f}",
    ]
    if emission is not None:
        lines.extend([
            "emission_enabled = true",
            f"emission = Color({emission[0]:.3f}, {emission[1]:.3f}, {emission[2]:.3f}, 1.0)",
            f"emission_energy_multiplier = {emission_energy:.2f}",
        ])
    (MAT_DIR / f"{name}.tres").write_text("\n".join(lines) + "\n", encoding="utf-8")


def build_dry_concrete_orm() -> None:
    """Deriva ORM mate para hormigón seco (G en [0.87..0.98]) reservando reflejos intensos a charcos."""
    TEX_DIR.mkdir(parents=True, exist_ok=True)
    src = np.array(Image.open(CONCRETE_034_ORM).convert("RGB"), dtype=np.float32) / 255.0
    g_min, g_max = float(src[..., 1].min()), float(src[..., 1].max())
    norm_g = (src[..., 1] - g_min) / max(g_max - g_min, 1e-5)
    src[..., 1] = 0.87 + norm_g * 0.11
    src[..., 2] = 0.0
    Image.fromarray(np.clip(src * 255.0, 0.0, 255.0).astype(np.uint8), "RGB").save(TEX_DIR / "mat_z0_concrete_dry_orm.png")


def write_all_materials() -> None:
    build_dry_concrete_orm()
    # Hormigón muros/pilastras/techo/suelo mate; reflejos intensos reservados a mat_z0_wet_puddle
    c_alb = "res://assets/textures/bd049/mat_concrete_034_albedo.png"
    c_nor = "res://assets/textures/bd049/mat_concrete_034_normal.png"
    c_orm = "res://assets/textures/bd058/mat_z0_concrete_dry_orm.png"
    m_alb = "res://assets/textures/bd049/mat_metal_038_albedo.png"
    m_nor = "res://assets/textures/bd049/mat_metal_038_normal.png"
    m_orm = "res://assets/textures/bd049/mat_metal_038_orm.png"
    d_alb = "res://assets/textures/bd049/mat_diamond_plate_008c_albedo.png"
    d_nor = "res://assets/textures/bd049/mat_diamond_plate_008c_normal.png"
    d_orm = "res://assets/textures/bd049/mat_diamond_plate_008c_orm.png"

    _write_tres("mat_z0_concrete_wall", c_alb, c_nor, c_orm, albedo_tint=(0.54, 0.58, 0.60, 1.0), metallic=0.0, roughness=1.00, metallic_specular=0.14, normal_scale=0.58, uv_scale=(0.55, 0.55, 0.55), triplanar=True)
    _write_tres("mat_z0_concrete_dado", c_alb, c_nor, c_orm, albedo_tint=(0.36, 0.40, 0.42, 1.0), metallic=0.0, roughness=0.96, metallic_specular=0.18, normal_scale=0.55, uv_scale=(0.60, 0.60, 0.60), triplanar=True)
    _write_tres("mat_z0_concrete_floor", c_alb, c_nor, c_orm, albedo_tint=(0.42, 0.46, 0.48, 1.0), metallic=0.0, roughness=0.97, metallic_specular=0.18, normal_scale=0.50, uv_scale=(0.55, 0.55, 0.55), triplanar=True)
    _write_tres("mat_z0_concrete_ceiling", c_alb, c_nor, c_orm, albedo_tint=(0.36, 0.39, 0.41, 1.0), metallic=0.0, roughness=1.00, metallic_specular=0.12, normal_scale=0.48, uv_scale=(0.45, 0.45, 0.45), triplanar=True)
    _write_tres("mat_z0_steel_dark", m_alb, m_nor, m_orm, albedo_tint=(0.72, 0.78, 0.76, 1.0), metallic=0.88, roughness=0.76, normal_scale=0.85, uv_scale=(0.65, 0.65, 0.65), triplanar=True)
    _write_tres("mat_z0_steel_beam", m_alb, m_nor, m_orm, albedo_tint=(0.54, 0.60, 0.62, 1.0), metallic=0.85, roughness=0.72, normal_scale=0.80, uv_scale=(0.70, 0.70, 0.70), triplanar=True)
    _write_tres("mat_z0_galvanized", m_alb, m_nor, m_orm, albedo_tint=(0.76, 0.80, 0.82, 1.0), metallic=1.0, roughness=0.66, normal_scale=0.85, uv_scale=(0.8, 0.8, 0.8), triplanar=True)
    _write_tres("mat_z0_diamond_plate", d_alb, d_nor, d_orm, albedo_tint=(0.72, 0.76, 0.74, 1.0), metallic=1.0, roughness=0.82, normal_scale=1.25, uv_scale=(1.2, 1.2, 1.2), triplanar=True)

    _write_tres(
        "mat_z0_pipe_green",
        "res://assets/textures/bd058/mat_z0_pipe_green_albedo.png",
        "res://assets/textures/bd058/mat_z0_pipe_green_normal.png",
        "res://assets/textures/bd058/mat_z0_pipe_green_orm.png",
        metallic=1.0, roughness=1.0, normal_scale=1.05, uv_scale=(0.7, 0.7, 0.7), triplanar=True,
    )
    _write_tres(
        "mat_z0_hazard_chevron",
        "res://assets/textures/bd058/mat_z0_hazard_chevron_albedo.png",
        "res://assets/textures/bd058/mat_z0_hazard_chevron_normal.png",
        "res://assets/textures/bd058/mat_z0_hazard_chevron_orm.png",
        metallic=1.0, roughness=1.0, normal_scale=1.0,
    )
    _write_tres(
        "mat_z0_wet_puddle",
        "res://assets/textures/bd058/mat_z0_wet_puddle_albedo.png",
        "res://assets/textures/bd058/mat_z0_wet_puddle_normal.png",
        "res://assets/textures/bd058/mat_z0_wet_puddle_orm.png",
        metallic=0.0, roughness=0.08, metallic_specular=0.88, normal_scale=0.45, transparency_alpha=True,
    )

    for sname in ("sign_z0_erebus_main", "sign_z0_sector_z1", "sign_z0_sector_z5ne", "sign_z0_field_map", "sign_z0_hazard_hv"):
        _write_tres(
            f"mat_{sname}",
            f"res://assets/textures/bd058/branding/{sname}_albedo.png",
            f"res://assets/textures/bd058/branding/{sname}_normal.png",
            f"res://assets/textures/bd058/branding/{sname}_orm.png",
            metallic=1.0, roughness=1.0, normal_scale=0.95,
        )

    _write_tres("mat_z0_prop_id_badge", "res://assets/textures/bd058/branding/prop_id_badge_albedo.png", roughness=0.25, metallic=0.08)
    _write_tres("mat_z0_prop_doc_form", "res://assets/textures/bd058/branding/prop_doc_form_albedo.png", roughness=0.86, metallic=0.0)

    _write_flat_tres("mat_z0_valve_red", (0.52, 0.14, 0.10, 1.0), metallic=0.35, roughness=0.52)
    _write_flat_tres("mat_z0_rubber_cable", (0.09, 0.10, 0.11, 1.0), metallic=0.05, roughness=0.72)
    _write_flat_tres("mat_z0_emergency_glass", (0.85, 0.54, 0.17, 1.0), metallic=0.1, roughness=0.18, emission=(0.88, 0.54, 0.16), emission_energy=2.2)
    _write_flat_tres("mat_z0_fluo_tube", (0.28, 0.32, 0.34, 1.0), metallic=0.05, roughness=0.22, emission=(0.76, 0.90, 0.94), emission_energy=0.0)
    _write_flat_tres("mat_z0_door_glass", (0.04, 0.06, 0.07, 0.85), metallic=0.15, roughness=0.12)


def main() -> None:
    generate_textures()
    write_all_materials()
    print("BD058_Z0_MATERIALS_DONE", MAT_DIR)


if __name__ == "__main__":
    main()
