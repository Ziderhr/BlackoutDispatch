#!/usr/bin/env python3
"""
BD-058 — Hojas Comparativas Antes vs Después (BD-056 vs BD-058) + Paquete de Revisión
en `/home/ziderhr/Escritorio/BLACKOUT_DISPATCH_REVIEW/11_BD058_THE_GRID_Z0_Y_MARCA/`.
"""

from __future__ import annotations

import shutil
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

REPO = Path("/home/ziderhr/Proyectos/BlackoutDispatch.BD-058")
CAPS = REPO / "samples/bd058_z0_architecture/captures"
BRAND = REPO / "assets/branding/erebus_grid_systems"
OUT_DIR = Path("/home/ziderhr/Escritorio/BLACKOUT_DISPATCH_REVIEW/11_BD058_THE_GRID_Z0_Y_MARCA")

FONT_B = "/usr/share/fonts/noto/NotoSans-Bold.ttf"
FONT_R = "/usr/share/fonts/noto/NotoSans-Regular.ttf"
fb = ImageFont.truetype(FONT_B, 30) if Path(FONT_B).exists() else ImageFont.load_default()
fm = ImageFont.truetype(FONT_B, 20) if Path(FONT_B).exists() else ImageFont.load_default()
fs = ImageFont.truetype(FONT_R, 17) if Path(FONT_R).exists() else ImageFont.load_default()


def fit_box(path: Path, bw: int, bh: int) -> Image.Image:
    im = Image.open(path).convert("RGB")
    im.thumbnail((bw, bh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGB", (bw, bh), (14, 17, 21))
    canvas.paste(im, ((bw - im.width) // 2, (bh - im.height) // 2))
    return canvas


def build_triple_compare(title: str, subtitle: str, panels: list[tuple[str, Path, tuple[int, int, int]]], out_path: Path) -> None:
    W, H = 1920, 1080
    c = Image.new("RGB", (W, H), (11, 14, 18))
    d = ImageDraw.Draw(c)
    d.text((28, 18), title, font=fb, fill=(238, 242, 246))
    d.text((28, 56), subtitle, font=fs, fill=(168, 182, 192))

    # 3 paneles lado a lado o 2 arriba + 1 abajo
    pw = 604
    ph = 380
    for idx, (lbl, p, brd) in enumerate(panels):
        x0 = 28 + idx * (pw + 26)
        y0 = 104
        d.rectangle([x0, y0, x0 + pw, y0 + 36], fill=(22, 30, 38))
        d.text((x0 + 10, y0 + 7), lbl, font=fm, fill=brd)
        c.paste(fit_box(p, pw, ph - 36), (x0, y0 + 36))
        d.rectangle([x0, y0, x0 + pw, y0 + ph], outline=brd, width=2)

    # Panel grande inferior con el detalle completo BD-058 en energía / primer plano
    big_lbl, big_p, big_brd = panels[-1]
    bx0, by0, bw, bh = 28, 504, W - 56, H - 524
    d.rectangle([bx0, by0, bx0 + bw, by0 + 34], fill=(22, 36, 44))
    d.text((bx0 + 12, by0 + 6), f"AMPLIACIÓN 1080P · {big_lbl}", font=fm, fill=(180, 228, 245))
    c.paste(fit_box(big_p, bw, bh - 34), (bx0, by0 + 34))
    d.rectangle([bx0, by0, bx0 + bw, by0 + bh], outline=big_brd, width=2)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    c.save(out_path, optimize=True)
    print("COMPARE_WRITTEN:", out_path)


def build_two_panel(title: str, subtitle: str, left: tuple[str, Path, tuple[int, int, int]], right: tuple[str, Path, tuple[int, int, int]], out_path: Path) -> None:
    W, H = 1920, 1080
    c = Image.new("RGB", (W, H), (11, 14, 18))
    d = ImageDraw.Draw(c)
    d.text((28, 18), title, font=fb, fill=(238, 242, 246))
    d.text((28, 56), subtitle, font=fs, fill=(168, 182, 192))
    pw = 918
    ph = 600
    for idx, (lbl, p, brd) in enumerate([left, right]):
        x0 = 28 + idx * (pw + 28)
        y0 = 110
        d.rectangle([x0, y0, x0 + pw, y0 + 38], fill=(24, 30, 36))
        d.text((x0 + 12, y0 + 8), lbl, font=fm, fill=brd)
        c.paste(fit_box(p, pw, ph - 38), (x0, y0 + 38))
        d.rectangle([x0, y0, x0 + pw, y0 + ph], outline=brd, width=2)
    # Tira inferior extra con mapa y puerta abierta
    for idx, (lbl, p) in enumerate([
        ("PLANO DE CAMPO Z0 + VÁLVULA", CAPS / "after_04_plano_campo_muro_norte.png"),
        ("PUERTA BLINDADA MAIN ENTRANCE ABIERTA", CAPS / "after_05_puerta_z1_abierta.png"),
    ]):
        x0 = 28 + idx * (pw + 28)
        y0 = 726
        th = H - y0 - 20
        d.rectangle([x0, y0, x0 + pw, y0 + 32], fill=(22, 34, 42))
        d.text((x0 + 12, y0 + 5), lbl, font=fm, fill=(190, 224, 240))
        c.paste(fit_box(p, pw, th - 32), (x0, y0 + 32))
        d.rectangle([x0, y0, x0 + pw, y0 + th], outline=(76, 138, 178), width=2)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    c.save(out_path, optimize=True)
    print("COMPARE_WRITTEN:", out_path)


def assemble() -> None:
    d_brand = OUT_DIR / "01_IDENTIDAD_EREBUS_GRID_SYSTEMS"
    d_caps = OUT_DIR / "02_Z0_CAPTURAS_CAMARA_JUGADOR_1080P"
    d_comp = OUT_DIR / "03_COMPARATIVAS_ANTES_VS_DESPUES"
    d_bench = OUT_DIR / "04_ESCENA_JUGABLE_Y_RENDIMIENTO"
    for d in (d_brand / "svg", d_brand / "png", d_brand / "aplicaciones", d_caps, d_comp, d_bench):
        d.mkdir(parents=True, exist_ok=True)

    for f in (BRAND / "svg").glob("*.svg"):
        shutil.copy2(f, d_brand / "svg" / f.name)
    for f in (BRAND / "png").glob("*.png"):
        shutil.copy2(f, d_brand / "png" / f.name)
    for f in (BRAND / "applications").glob("*.png"):
        shutil.copy2(f, d_brand / "aplicaciones" / f.name)

    for f in CAPS.glob("*.png"):
        shutil.copy2(f, d_caps / f.name)

    bench_json = REPO / "samples/bd058_z0_architecture/bd058_z0_benchmark.json"
    if bench_json.exists():
        shutil.copy2(bench_json, d_bench / bench_json.name)

    build_triple_compare(
        "COMPARATIVA BD-058 · Z0 COMPUERTA NORTE (-25m) Y SEÑALÉTICA EREBUS",
        "Misma cámara real de jugador (1,62 m, FOV 75°) | BD-056 Greybox vs BD-058 Apagón+Linterna vs BD-058 Energía Restablecida",
        [
            ("ANTES · BD-056 GREYBOX (Apagón)", CAPS / "before_01_entrada_norte.png", (195, 110, 110)),
            ("DESPUÉS · BD-058 APAGÓN + LINTERNA", CAPS / "after_01_blackout_entrada_norte.png", (232, 168, 84)),
            ("DESPUÉS · BD-058 ENERGÍA RESTABLECIDA", CAPS / "after_01_powered_entrada_norte.png", (118, 214, 198)),
        ],
        d_comp / "COMPARATIVA_Z0_ENTRADA_Y_COMPUERTA_NORTE.png",
    )

    build_triple_compare(
        "COMPARATIVA BD-058 · Z0 PORTALES Z1/Z5-NE, BANDEJAS Y TUBERÍAS",
        "Preserva gálibos 1,60×2,80 m, controles Near/Far y estado dinámico Apagón vs Energía",
        [
            ("ANTES · BD-056 GREYBOX", CAPS / "before_03_portales_sur_este.png", (195, 110, 110)),
            ("DESPUÉS · BD-058 APAGÓN + LINTERNA", CAPS / "after_03_blackout_portales_sur_este.png", (232, 168, 84)),
            ("DESPUÉS · BD-058 ENERGÍA RESTABLECIDA", CAPS / "after_03_powered_portales_sur_este.png", (118, 214, 198)),
        ],
        d_comp / "COMPARATIVA_Z0_PORTALES_Y_INSTALACIONES.png",
    )

    build_two_panel(
        "COMPARATIVA BD-058 · Z0 RECEPCIÓN, NARRATIVA CC0 Y ACCESO Z1",
        "Mostrador con ArchiveRecord, radio, CRT, lámpara, bitácora EGS-FORM-204, credencial técnica y Plano de Campo",
        ("ANTES · BD-056 GREYBOX (Mostrador)", CAPS / "before_02_mostrador_narrativa.png", (195, 110, 110)),
        ("DESPUÉS · BD-058 ALTA FIDELIDAD (Linterna)", CAPS / "after_02_blackout_mostrador_narrativa.png", (232, 168, 84)),
        d_comp / "COMPARATIVA_Z0_RECEPCION_Y_DETALLES.png",
    )
    print("BD058_REVIEW_ASSEMBLED:", OUT_DIR)


if __name__ == "__main__":
    assemble()
