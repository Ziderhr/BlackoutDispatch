#!/usr/bin/env python3
"""
BD-058 — Identidad Corporativa Oficial de Erebus Grid Systems (EGS)
Genera:
  1) Logotipos vectoriales (.svg): color, monocromo claro, monocromo oscuro e isotipo.
  2) PNGs transparentes nítidos vía rsvg-convert (sin artefactos ni fondo sólido).
  3) Aplicaciones coherentes PBR/2D para señalética Z0, vehículos, credenciales,
     uniformes y documentación oficial, más hoja maestra de presentación 1080p.
"""

from __future__ import annotations

import subprocess
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path("/home/ziderhr/Proyectos/BlackoutDispatch.BD-058")
BRAND_DIR = REPO_ROOT / "assets/branding/erebus_grid_systems"
SVG_DIR = BRAND_DIR / "svg"
PNG_DIR = BRAND_DIR / "png"
APP_DIR = BRAND_DIR / "applications"
TEX_SIGN_DIR = REPO_ROOT / "assets/textures/bd058/branding"

FONT_SANS_B = "/usr/share/fonts/noto/NotoSans-Bold.ttf"
FONT_SANS_R = "/usr/share/fonts/noto/NotoSans-Regular.ttf"
FONT_MONO_B = "/usr/share/fonts/noto/NotoSansMono-Bold.ttf"


def _ensure_dirs() -> None:
    for d in (SVG_DIR, PNG_DIR, APP_DIR, TEX_SIGN_DIR):
        d.mkdir(parents=True, exist_ok=True)


def _emblem_svg_group(tx: float, ty: float, scale: float, primary: str, accent: str, cutout: str | None) -> str:
    """
    Isotipo oficial EGS: bastidor octogonal blindado + tres conductores subterráneos
    convergiendo hacia cámara de transformador de alta tensión (-25m).
    Coordenadas en caja local 0..200 x 0..200.
    """
    inner_bg = f'<polygon points="48,14 152,14 186,48 186,152 152,186 48,186 14,152 14,48" fill="{cutout}" />' if cutout else ""
    return f"""
  <g transform="translate({tx},{ty}) scale({scale})">
    {inner_bg}
    <!-- Marco estructural exterior biselado -->
    <polygon points="46,10 154,10 190,46 190,154 154,190 46,190 10,154 10,46"
             fill="none" stroke="{primary}" stroke-width="11" stroke-linejoin="miter"/>
    <!-- Escuadras de esquina / bridas -->
    <polygon points="52,22 148,22 178,52 178,148 148,178 52,178 22,148 22,52"
             fill="none" stroke="{primary}" stroke-width="3.5" opacity="0.65"/>
    <!-- Tres barras colectoras verticales descendiendo al subsuelo -->
    <rect x="52" y="34" width="16" height="62" fill="{primary}"/>
    <rect x="92" y="34" width="16" height="44" fill="{accent}"/>
    <rect x="132" y="34" width="16" height="62" fill="{primary}"/>
    <!-- Nodo colector horizontal y corte de cámara (-25m) -->
    <polygon points="40,104 92,104 92,120 54,120 54,146 146,146 146,120 108,120 108,104 160,104 160,162 40,162"
             fill="{primary}"/>
    <!-- Núcleo energético partido / brecha de alta tensión en ámbar -->
    <polygon points="84,88 116,88 106,116 122,116 94,144 98,118 82,118" fill="{accent}"/>
    <!-- Remaches técnicos -->
    <circle cx="34" cy="52" r="3.5" fill="{primary}"/>
    <circle cx="166" cy="52" r="3.5" fill="{primary}"/>
    <circle cx="34" cy="148" r="3.5" fill="{primary}"/>
    <circle cx="166" cy="148" r="3.5" fill="{primary}"/>
  </g>
"""


def write_svg_and_render_png() -> dict[str, Path]:
    outputs: dict[str, Path] = {}

    # 1. Isotipo solo (1024x1024 transparente)
    mark_specs = [
        ("egs_mark_color", "#E6ECEF", "#D98A2B", "#0E1317"),
        ("egs_mark_mono_light", "#F0F4F6", "#F0F4F6", None),
        ("egs_mark_mono_dark", "#101518", "#101518", None),
    ]
    for name, pri, acc, bg in mark_specs:
        svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 240 240" width="1024" height="1024">
{_emblem_svg_group(20, 20, 1.0, pri, acc, bg)}
</svg>
"""
        svg_p = SVG_DIR / f"{name}.svg"
        png_p = PNG_DIR / f"{name}.png"
        svg_p.write_text(svg, encoding="utf-8")
        subprocess.run(["rsvg-convert", "-w", "1024", "-h", "1024", str(svg_p), "-o", str(png_p)], check=True)
        outputs[f"{name}_svg"] = svg_p
        outputs[f"{name}_png"] = png_p

    # 2. Horizontal completo (2048x512 transparente)
    horiz_specs = [
        ("egs_logo_color", "#E8EEF2", "#D98A2B", "#7E949E", "#0E1317"),
        ("egs_logo_mono_light", "#F0F4F6", "#F0F4F6", "#D2DCE0", None),
        ("egs_logo_mono_dark", "#101518", "#101518", "#364146", None),
    ]
    for name, pri, acc, sub_col, bg in horiz_specs:
        svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 300" width="2048" height="512">
{_emblem_svg_group(26, 26, 1.24, pri, acc, bg)}
  <rect x="294" y="42" width="6" height="216" fill="{acc}"/>
  <text x="330" y="138" font-family="Noto Sans, Liberation Sans, sans-serif" font-weight="800"
        font-size="112" letter-spacing="14" fill="{pri}">EREBUS</text>
  <text x="334" y="198" font-family="JetBrainsMono Nerd Font, Noto Sans, monospace" font-weight="700"
        font-size="40" letter-spacing="10" fill="{acc}">GRID SYSTEMS</text>
  <text x="336" y="244" font-family="JetBrainsMono Nerd Font, monospace" font-weight="600"
        font-size="22" letter-spacing="5" fill="{sub_col}">INFRAESTRUCTURA SUBTERRÁNEA · SECTOR ENERGÉTICO</text>
</svg>
"""
        svg_p = SVG_DIR / f"{name}.svg"
        png_p = PNG_DIR / f"{name}.png"
        svg_p.write_text(svg, encoding="utf-8")
        subprocess.run(["rsvg-convert", "-w", "2048", "-h", "512", str(svg_p), "-o", str(png_p)], check=True)
        outputs[f"{name}_svg"] = svg_p
        outputs[f"{name}_png"] = png_p

    # 3. Versión compacta vertical para puertas/vehículos/cajas (1200x1200 transparente)
    for name, pri, acc, bg in [
        ("egs_logo_compact_color", "#E8EEF2", "#D98A2B", "#0E1317"),
        ("egs_logo_compact_mono_light", "#F0F4F6", "#F0F4F6", None),
        ("egs_logo_compact_mono_dark", "#101518", "#101518", None),
    ]:
        svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 600" width="1024" height="1024">
{_emblem_svg_group(135, 36, 1.65, pri, acc, bg)}
  <text x="300" y="458" text-anchor="middle" font-family="Noto Sans, sans-serif" font-weight="800"
        font-size="82" letter-spacing="10" fill="{pri}">EREBUS</text>
  <line x1="90" y1="482" x2="510" y2="482" stroke="{acc}" stroke-width="5"/>
  <text x="300" y="532" text-anchor="middle" font-family="JetBrainsMono Nerd Font, monospace" font-weight="700"
        font-size="34" letter-spacing="8" fill="{acc}">GRID SYSTEMS</text>
</svg>
"""
        svg_p = SVG_DIR / f"{name}.svg"
        png_p = PNG_DIR / f"{name}.png"
        svg_p.write_text(svg, encoding="utf-8")
        subprocess.run(["rsvg-convert", "-w", "1024", "-h", "1024", str(svg_p), "-o", str(png_p)], check=True)
        outputs[f"{name}_svg"] = svg_p
        outputs[f"{name}_png"] = png_p

    return outputs


def _add_industrial_weathering(albedo: Image.Image, rust_strength: float = 0.22, seed: int = 7) -> tuple[Image.Image, Image.Image, Image.Image]:
    """Genera textura weathered Albedo + NormalGL + ORM a partir de una placa limpia."""
    rng = np.random.default_rng(seed)
    w, h = albedo.size
    arr = np.asarray(albedo.convert("RGB"), dtype=np.float32)

    # Suciedad y rayones sutiles en banda superior/inferior y esquinas
    y_grid = np.linspace(0.0, 1.0, h)[:, None]
    x_grid = np.linspace(0.0, 1.0, w)[None, :]
    edge_wear = np.clip((np.abs(x_grid - 0.5) * 2.0) ** 4 + (np.abs(y_grid - 0.5) * 2.0) ** 4, 0.0, 1.0)
    noise_low = rng.normal(0.5, 0.22, (max(8, h // 16), max(8, w // 16))).astype(np.float32)
    noise_img = Image.fromarray(np.clip(noise_low * 255.0, 0, 255).astype(np.uint8)).resize((w, h), Image.Resampling.BICUBIC)
    grime = (np.asarray(noise_img, dtype=np.float32) / 255.0)
    rust_mask = np.clip(edge_wear * 0.55 + (grime - 0.45) * 0.85, 0.0, 1.0) * rust_strength

    rust_col = np.array([92.0, 48.0, 26.0], dtype=np.float32)
    arr = arr * (1.0 - rust_mask[:, :, None]) + rust_col * rust_mask[:, :, None]
    # Escurrimiento vertical sutil de condensación
    streak = rng.uniform(0.88, 1.04, (1, w)).astype(np.float32)
    arr = np.clip(arr * streak[:, :, None], 0.0, 255.0)

    rough = np.clip(0.36 + grime * 0.25 + rust_mask * 0.48, 0.22, 0.94)
    metal = np.clip(0.35 - rust_mask * 0.30, 0.02, 0.65)
    ao = np.clip(1.0 - edge_wear * 0.32 - grime * 0.12, 0.45, 1.0)

    # Normal muy sutil desde variación + bisel de remaches/placa
    bump = grime * 0.5 + rust_mask * 1.4
    gx = np.gradient(bump, axis=1) * 1.6
    gy = np.gradient(bump, axis=0) * 1.6
    nz = np.ones_like(gx)
    norm_len = np.sqrt(gx * gx + gy * gy + nz * nz)
    nx = (-gx / norm_len) * 0.5 + 0.5
    ny = (gy / norm_len) * 0.5 + 0.5
    nzz = (nz / norm_len) * 0.5 + 0.5
    nor_arr = np.stack([nx, ny, nzz], axis=-1) * 255.0
    orm_arr = np.stack([ao, rough, metal], axis=-1) * 255.0

    return (
        Image.fromarray(arr.astype(np.uint8), "RGB"),
        Image.fromarray(nor_arr.astype(np.uint8), "RGB"),
        Image.fromarray(orm_arr.astype(np.uint8), "RGB"),
    )


def _draw_rivets(draw: ImageDraw.ImageDraw, w: int, h: int, pad: int = 24) -> None:
    for rx in (pad, w - pad):
        for ry in (pad, h - pad):
            draw.ellipse([rx - 10, ry - 10, rx + 10, ry + 10], fill=(22, 26, 29), outline=(105, 114, 120), width=2)


def build_signage_and_applications() -> None:
    logo_h = Image.open(PNG_DIR / "egs_logo_color.png").convert("RGBA")
    mark_col = Image.open(PNG_DIR / "egs_mark_color.png").convert("RGBA")
    mark_light = Image.open(PNG_DIR / "egs_mark_mono_light.png").convert("RGBA")
    mark_dark = Image.open(PNG_DIR / "egs_mark_mono_dark.png").convert("RGBA")
    fb_big = ImageFont.truetype(FONT_SANS_B, 78)
    fb_med = ImageFont.truetype(FONT_SANS_B, 54)
    fm_med = ImageFont.truetype(FONT_MONO_B, 34)
    fm_sm = ImageFont.truetype(FONT_MONO_B, 25)
    fr_sm = ImageFont.truetype(FONT_SANS_R, 28)

    # --- A. Señalética Z0 PBR (Albedo/Normal/ORM) ---
    signs = [
        ("sign_z0_erebus_main", (1792, 512), "SECTOR Z0 · ENTRADA Y RECEPCIÓN", "NIVEL -25.0 m · COMPUERTA ESTANCA MONTACARGAS", (18, 25, 29), (217, 138, 43)),
        ("sign_z0_sector_z1", (1280, 384), "SECTOR Z1 · NODO CENTRAL >>", "RUTA PRINCIPAL · ACCESO RESTRINGIDO", (22, 31, 33), (206, 224, 212)),
        ("sign_z0_sector_z5ne", (1280, 384), "Z5-NE · TÚNEL DE SERVICIO", "CONDUCCIÓN TÉCNICA Y MANTENIMIENTO", (24, 29, 32), (217, 138, 43)),
        ("sign_z0_field_map", (1024, 256), "PLANO DE CAMPO · THE GRID", "EREBUS GRID SYSTEMS // RUTA Z0–Z3", (20, 28, 30), (138, 206, 178)),
        ("sign_z0_hazard_hv", (768, 512), "ALTA TENSIÓN · 13.8 kV", "USO OBLIGATORIO DE EPP · ÁREA PRESURIZADA", (32, 24, 20), (232, 162, 46)),
    ]
    for sname, (sw, sh), line1, line2, bg, accent in signs:
        base = Image.new("RGB", (sw, sh), bg)
        draw = ImageDraw.Draw(base)
        # Borde metálico y barra acento izquierda
        draw.rectangle([8, 8, sw - 9, sh - 9], outline=(84, 96, 102), width=5)
        draw.rectangle([16, 16, 40, sh - 17], fill=accent)
        # Franjas de seguridad si es hazard
        if "hazard" in sname:
            for k in range(-4, 20):
                x0 = k * 64
                draw.polygon([(x0, 16), (x0 + 32, 16), (x0 + 10, 56), (x0 - 22, 56)], fill=(217, 138, 43))
                draw.polygon([(x0, sh - 56), (x0 + 32, sh - 56), (x0 + 10, sh - 16), (x0 - 22, sh - 16)], fill=(217, 138, 43))
            mk = mark_col.resize((128, 128), Image.Resampling.LANCZOS)
            base.paste(mk, (58, (sh - 128) // 2), mk)
            draw.text((208, 148), line1, font=fb_med, fill=(242, 224, 180))
            draw.text((210, 224), line2, font=fm_sm, fill=(208, 188, 152))
            draw.text((210, 276), "EREBUS GRID SYSTEMS // NORM. EGS-HV-09", font=fm_sm, fill=(140, 148, 152))
        else:
            mk_sz = min(sh - 86, 220)
            mk = mark_col.resize((mk_sz, mk_sz), Image.Resampling.LANCZOS)
            base.paste(mk, (64, (sh - mk_sz) // 2), mk)
            tx = 86 + mk_sz
            f1 = fb_big if sw >= 1600 else fb_med
            draw.text((tx, sh // 2 - 64), line1, font=f1, fill=(236, 241, 244))
            draw.text((tx + 2, sh // 2 + 16), line2, font=fm_sm if sw < 1600 else fm_med, fill=accent)
        _draw_rivets(draw, sw, sh, 28)
        alb, nor, orm = _add_industrial_weathering(base, rust_strength=0.20, seed=abs(hash(sname)) % 1000)
        alb.save(TEX_SIGN_DIR / f"{sname}_albedo.png", optimize=True)
        nor.save(TEX_SIGN_DIR / f"{sname}_normal.png", optimize=True)
        orm.save(TEX_SIGN_DIR / f"{sname}_orm.png", optimize=True)

    # --- B. Aplicación 1: Decal para Vehículos (transparente 2048x1024) ---
    veh = Image.new("RGBA", (2048, 1024), (0, 0, 0, 0))
    vd = ImageDraw.Draw(veh)
    # Banda utilitaria ocre dividida (estilo camioneta BD-053 / BD-054)
    vd.rectangle([40, 620, 2008, 690], fill=(210, 134, 42, 232))
    vd.rectangle([40, 704, 2008, 722], fill=(210, 134, 42, 200))
    ml = logo_h.resize((1320, 330), Image.Resampling.LANCZOS)
    veh.paste(ml, (120, 220), ml)
    vd.text((130, 566), "UNIDAD DE CAMPO EGS-04  //  MANTENIMIENTO DE RED SUBTERRÁNEA", font=fm_med, fill=(232, 238, 242, 240))
    veh.save(APP_DIR / "egs_decal_vehicle_door.png", optimize=True)

    # --- C. Aplicación 2: Credencial Corporativa Oficial (1024x1536) ---
    badge = Image.new("RGB", (1024, 1536), (222, 228, 230))
    bd = ImageDraw.Draw(badge)
    bd.rectangle([0, 0, 1024, 340], fill=(16, 22, 26))
    bd.rectangle([0, 340, 1024, 372], fill=(217, 138, 43))
    # Ranura de cordón
    bd.rounded_rectangle([412, 34, 612, 72], radius=16, fill=(8, 10, 12), outline=(92, 104, 110), width=4)
    lh_badge = Image.open(PNG_DIR / "egs_logo_color.png").convert("RGBA").resize((860, 215), Image.Resampling.LANCZOS)
    badge.paste(lh_badge, (82, 98), lh_badge)
    # Área foto técnica / silueta
    bd.rectangle([76, 436, 426, 866], fill=(42, 52, 58), outline=(18, 24, 28), width=6)
    bd.ellipse([172, 498, 330, 656], fill=(104, 116, 122))
    bd.pieslice([112, 676, 390, 940], 180, 360, fill=(64, 78, 84))
    bd.text((92, 824), "SIN VERIF. BIOM.", font=fm_sm, fill=(217, 138, 43))
    # Datos técnico
    bd.text((466, 444), "REYES, DANIEL", font=fb_med, fill=(16, 21, 24))
    bd.text((466, 514), "ING. RESTABLECIMIENTO", font=fm_med, fill=(42, 56, 54))
    bd.line([(466, 574), (948, 574)], fill=(150, 162, 166), width=3)
    bd.text((466, 602), "ID: EGS-0419-DR", font=fm_med, fill=(20, 26, 30))
    bd.text((466, 654), "NIVEL: ACCESO N3", font=fm_med, fill=(20, 26, 30))
    bd.text((466, 706), "SECTOR: Z0 – Z3 / GRID", font=fm_med, fill=(168, 88, 22))
    bd.text((466, 758), "CUOTA: -25m / SUBEST.", font=fm_sm, fill=(48, 58, 62))
    # Banda inferior de código y firma
    bd.rectangle([76, 940, 948, 1240], fill=(206, 213, 216), outline=(142, 152, 158), width=3)
    bd.text((108, 968), "AUTORIZACIÓN OPERATIVA DE EMERGENCIA", font=fm_med, fill=(22, 28, 32))
    bd.text((108, 1022), "Portación obligatoria dentro de cámaras Z0–Z5.", font=fr_sm, fill=(52, 60, 66))
    bd.text((108, 1066), "En caso de apagón reportar a DISPATCH canal 04.", font=fr_sm, fill=(52, 60, 66))
    # Código de barras simulado
    for bi in range(44):
        bx = 108 + bi * 18
        bw = 4 if (bi * 7 + 3) % 5 < 2 else 10
        bd.rectangle([bx, 1134, bx + bw, 1214], fill=(16, 20, 24))
    bd.rectangle([0, 1340, 1024, 1536], fill=(16, 22, 26))
    bd.text((78, 1412), "EREBUS GRID SYSTEMS  ·  REG. CORP. 884-EGS", font=fm_med, fill=(217, 138, 43))
    badge.save(APP_DIR / "egs_id_badge_daniel.png", optimize=True)
    # Mini textura UV limpia para prop 3D sobre escritorio de Z0
    badge.resize((512, 768), Image.Resampling.LANCZOS).save(TEX_SIGN_DIR / "prop_id_badge_albedo.png", optimize=True)

    # --- D. Aplicación 3: Parche bordado para Uniformes (1024x1024) ---
    patch = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    pd = ImageDraw.Draw(patch)
    pd.polygon([(220, 72), (804, 72), (952, 220), (952, 804), (804, 952), (220, 952), (72, 804), (72, 220)],
               fill=(32, 42, 40, 255), outline=(217, 138, 43, 255), width=22)
    pd.polygon([(238, 106), (786, 106), (918, 238), (918, 786), (786, 918), (238, 918), (106, 786), (106, 238)],
               fill=None, outline=(186, 198, 192, 190), width=6)
    mk_p = mark_light.resize((460, 460), Image.Resampling.LANCZOS)
    patch.paste(mk_p, (282, 165), mk_p)
    pd.text((512, 690), "EREBUS", anchor="mm", font=ImageFont.truetype(FONT_SANS_B, 86), fill=(234, 240, 238, 255))
    pd.text((512, 772), "GRID SYSTEMS", anchor="mm", font=ImageFont.truetype(FONT_MONO_B, 42), fill=(217, 138, 43, 255))
    pd.text((512, 840), "OPERACIONES CAMPO", anchor="mm", font=ImageFont.truetype(FONT_MONO_B, 28), fill=(192, 202, 198, 235))
    patch.save(APP_DIR / "egs_uniform_patch.png", optimize=True)

    # --- E. Aplicación 4: Documentación Oficial (Header UI + Formulario 3D Portapapeles) ---
    doc_hdr = Image.new("RGBA", (1600, 220), (14, 19, 23, 245))
    hd = ImageDraw.Draw(doc_hdr)
    hd.rectangle([0, 206, 1600, 220], fill=(217, 138, 43, 255))
    lh_doc = logo_h.resize((680, 170), Image.Resampling.LANCZOS)
    doc_hdr.paste(lh_doc, (36, 18), lh_doc)
    hd.text((1556, 72), "EXPEDIENTE TÉCNICO // SECTOR THE GRID", anchor="rm", font=fm_med, fill=(218, 226, 230, 255))
    hd.text((1556, 130), "ARCHIVO DE MANTENIMIENTO EGS-FORM-204", anchor="rm", font=fm_sm, fill=(217, 138, 43, 255))
    doc_hdr.save(APP_DIR / "egs_document_header.png", optimize=True)

    form = Image.new("RGB", (1024, 1408), (216, 212, 198))
    fd = ImageDraw.Draw(form)
    fd.rectangle([48, 48, 976, 196], outline=(24, 30, 34), width=4)
    mk_d = mark_dark.resize((120, 120), Image.Resampling.LANCZOS)
    form.paste(mk_d, (64, 62), mk_d)
    fd.text((208, 72), "EREBUS GRID SYSTEMS", font=fb_med, fill=(18, 22, 26))
    fd.text((208, 134), "BITÁCORA DE TURNO · SECTOR Z0 (-25m)", font=fm_sm, fill=(44, 52, 56))
    y = 240
    lines = [
        "REF: AUDITORÍA CARGA FANTASMA // NIVEL -25 m",
        "RESPONSABLE TURNO: KOWALSKI, TOMÁS",
        "SUPERVISIÓN: VARGAS, ELENA / REYES, DANIEL",
        "ESTADO RED: APAGÓN EN SECTORES Z0–Z3",
        "----------------------------------------------",
        "[!] DESVÍO NO AUTORIZADO EN RAMAL Z2 -> B-01",
        "[!] LECTURAS DE TENSIÓN ANÓMALAS EN CANAL II",
        "[!] NO ABRIR COMPUERTA B-02 SIN PURGA PREVIA",
        "OBSERVACIONES: SELLO DE PRESIÓN NORTE ACTIVO.",
    ]
    for ln in lines:
        fd.text((64, y), ln, font=fm_sm, fill=(28, 34, 38))
        y += 58
    fd.rectangle([580, 1080, 930, 1190], outline=(164, 42, 34), width=5)
    fd.text((755, 1135), "CLASIFICADO // EGS", anchor="mm", font=fm_sm, fill=(164, 42, 34))
    form.save(APP_DIR / "egs_document_form.png", optimize=True)
    form.resize((512, 704), Image.Resampling.LANCZOS).save(TEX_SIGN_DIR / "prop_doc_form_albedo.png", optimize=True)


def build_brand_showcase_sheet() -> None:
    W, H = 1920, 1080
    canvas = Image.new("RGB", (W, H), (11, 14, 18))
    draw = ImageDraw.Draw(canvas)
    fb = ImageFont.truetype(FONT_SANS_B, 34)
    fm = ImageFont.truetype(FONT_SANS_B, 22)
    fs = ImageFont.truetype(FONT_MONO_B, 17)

    draw.text((34, 22), "BD-058 · IDENTIDAD CORPORATIVA OFICIAL: EREBUS GRID SYSTEMS (EGS)", font=fb, fill=(238, 242, 246))
    draw.text((34, 68), "Versiones vectoriales (.svg), PNG transparentes (color / monocromo) y aplicaciones sobre señalética, vehículos, credenciales, uniformes y documentos", font=fs, fill=(170, 184, 192))

    # Fila superior: Variantes de logotipo (Color | Mono Claro | Mono Oscuro | Isotipo)
    cards_top = [
        ("COLOR HORIZONTAL (.SVG / .PNG)", PNG_DIR / "egs_logo_color.png", (18, 24, 29)),
        ("MONOCROMO CLARO (.SVG / .PNG)", PNG_DIR / "egs_logo_mono_light.png", (28, 35, 40)),
        ("MONOCROMO OSCURO (.SVG / .PNG)", PNG_DIR / "egs_logo_mono_dark.png", (218, 224, 226)),
    ]
    cw = 604
    for idx, (lbl, path, bg) in enumerate(cards_top):
        x0 = 34 + idx * (cw + 20)
        y0, ch = 112, 286
        draw.rectangle([x0, y0, x0 + cw, y0 + 34], fill=(24, 34, 42))
        draw.text((x0 + 12, y0 + 6), lbl, font=fs, fill=(217, 138, 43))
        draw.rectangle([x0, y0 + 34, x0 + cw, y0 + ch], fill=bg)
        im = Image.open(path).convert("RGBA")
        im.thumbnail((cw - 36, ch - 60), Image.Resampling.LANCZOS)
        canvas.paste(im, (x0 + (cw - im.width) // 2, y0 + 34 + (ch - 34 - im.height) // 2), im)
        draw.rectangle([x0, y0, x0 + cw, y0 + ch], outline=(68, 84, 94), width=2)

    # Fila inferior: 5 aplicaciones requeridas
    apps = [
        ("1. VEHÍCULOS (DECAL PUERTA)", APP_DIR / "egs_decal_vehicle_door.png", (34, 38, 42)),
        ("2. CREDENCIAL TÉCNICA", APP_DIR / "egs_id_badge_daniel.png", (24, 28, 32)),
        ("3. UNIFORME (PARCHE EGS)", APP_DIR / "egs_uniform_patch.png", (38, 48, 44)),
        ("4. DOCUMENTACIÓN OFICIAL", APP_DIR / "egs_document_form.png", (28, 32, 36)),
        ("5. SEÑALÉTICA Z0 (-25m)", TEX_SIGN_DIR / "sign_z0_erebus_main_albedo.png", (16, 20, 24)),
    ]
    aw = 354
    ay0, ah = 424, 622
    for idx, (lbl, path, bg) in enumerate(apps):
        x0 = 34 + idx * (aw + 20)
        draw.rectangle([x0, ay0, x0 + aw, ay0 + 36], fill=(22, 38, 46))
        draw.text((x0 + 10, ay0 + 8), lbl, font=fs, fill=(195, 228, 245))
        draw.rectangle([x0, ay0 + 36, x0 + aw, ay0 + ah], fill=bg)
        im = Image.open(path).convert("RGBA")
        im.thumbnail((aw - 24, ah - 56), Image.Resampling.LANCZOS)
        canvas.paste(im, (x0 + (aw - im.width) // 2, ay0 + 36 + (ah - 36 - im.height) // 2), im)
        draw.rectangle([x0, ay0, x0 + aw, ay0 + ah], outline=(76, 118, 138), width=2)

    out_sheet = APP_DIR / "EGS_IDENTIDAD_CORPORATIVA_BD058.png"
    canvas.save(out_sheet, optimize=True)
    print("BRAND_SHEET_WRITTEN:", out_sheet)


def main() -> None:
    _ensure_dirs()
    write_svg_and_render_png()
    build_signage_and_applications()
    build_brand_showcase_sheet()
    print("BD058_EGS_BRANDING_DONE")


if __name__ == "__main__":
    main()
