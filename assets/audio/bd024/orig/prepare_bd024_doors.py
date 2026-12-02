#!/usr/bin/env python3
"""
BD-024: Preparación fiel de SFX_Door_Metal_Open.wav y SFX_Door_Metal_Close.wav
a partir de los archivos originales seleccionados por el Director (Fabrizio84 en Freesound / Pixabay Content License).
- Lee los MP3 autorizados de un directorio de trabajo externo.
- Convierte a WAV PCM 16-bit mono a 48 kHz con procesamiento mínimo transparente:
  recorte limpio de silencios muertos, paso altos subsónico (30 Hz), fades suaves y ajuste lineal de ganancia.
"""

import argparse
from pathlib import Path
import subprocess
import wave
import numpy as np

SR = 48000
SOURCES = [
    (
        "freesound_community-opening-metal-door-98518.mp3",
        "SFX_Door_Metal_Open.wav",
        0.420,  # Inicio del toque/liberación de manija (descarta 0.42s de silencio muerto)
        2.350,  # Cola natural de chapa al decaer debajo de -38 dB
        0.008,  # Fade-in 8 ms
        0.220,  # Fade-out 220 ms
        -19.2,  # Ganancia lineal objetivo (LUFS aprox coherente sin compresión)
    ),
    (
        "freesound_community-closing-metal-door-44280.mp3",
        "SFX_Door_Metal_Close.wav",
        0.650,  # Descarta ruido previo de sala (0.00..0.65s); conserva impulso y portazo real (~1.15s relativo)
        3.250,  # Cola natural del portazo/pestillo metálico sin alargar silencio
        0.010,  # Fade-in 10 ms
        0.260,  # Fade-out 260 ms
        -19.0,  # Ganancia lineal objetivo
    ),
]


def load_mono_48k(path: Path) -> np.ndarray:
    raw = subprocess.check_output(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", path, "-ar", str(SR), "-ac", "1", "-f", "f32le", "-"]
    )
    x = np.frombuffer(raw, dtype=np.float32).astype(np.float64)
    return x - np.mean(x)


def highpass_30hz(x: np.ndarray) -> np.ndarray:
    n = len(x)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    w = 2.0 * np.pi * freqs / SR
    w0 = 2.0 * np.pi * 30.0 / SR
    alpha = np.sin(w0) / (2.0 * 0.707)
    cosw0 = np.cos(w0)
    b0, b1, b2 = (1 + cosw0) / 2, -(1 + cosw0), (1 + cosw0) / 2
    a0, a1, a2 = 1 + alpha, -2 * cosw0, 1 - alpha
    z1 = np.exp(-1j * w)
    z2 = z1 * z1
    H = (b0 + b1 * z1 + b2 * z2) / (a0 + a1 * z1 + a2 * z2)
    return np.fft.irfft(np.fft.rfft(x) * H, n=n).astype(np.float64)


def measure_ebur128(path: str) -> tuple[float, float, float]:
    out = subprocess.check_output(
        ["ffmpeg", "-hide_banner", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"],
        stderr=subprocess.STDOUT,
        text=True,
    )
    lufs = tpk = lra = -99.0
    for line in out.splitlines():
        if "I:" in line and "LUFS" in line:
            lufs = float(line.split("I:")[1].split("LUFS")[0].strip())
        elif "Peak:" in line and "dBFS" in line:
            tpk = float(line.split("Peak:")[1].split("dBFS")[0].strip())
        elif "LRA:" in line and "LU" in line:
            lra = float(line.split("LRA:")[1].split("LU")[0].strip())
    return lufs, tpk, lra


def write_wav_pcm16_mono(path: str, x: np.ndarray) -> None:
    arr = np.clip(x, -0.9999, 0.9999)
    pcm = (arr * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input_dir", type=Path)
    parser.add_argument("output_dir", type=Path)
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for orig_name, out_name, t0, t1, fin, fout, target_lufs in SOURCES:
        x = load_mono_48k(args.input_dir / orig_name)
        seg = x[int(round(t0 * SR)):int(round(t1 * SR))].copy()
        seg -= np.mean(seg)
        seg = highpass_30hz(seg)

        fi_n = int(round(fin * SR))
        fo_n = int(round(fout * SR))
        seg[:fi_n] *= np.sin(np.linspace(0.0, np.pi * 0.5, fi_n)) ** 2
        seg[-fo_n:] *= np.cos(np.linspace(0.0, np.pi * 0.5, fo_n)) ** 2

        out_path = str(args.output_dir / out_name)
        write_wav_pcm16_mono(out_path, seg)
        # Ajuste lineal puro a target_lufs conservando margen de pico >= -3.0 dBTP
        cur_lufs, cur_tpk, _ = measure_ebur128(out_path)
        gain_db = target_lufs - cur_lufs
        max_safe_db = -3.0 - cur_tpk
        applied_db = min(gain_db, max_safe_db)
        seg_norm = seg * (10.0 ** (applied_db / 20.0))
        write_wav_pcm16_mono(out_path, seg_norm)

        final_lufs, final_tpk, final_lra = measure_ebur128(out_path)
        dur = len(seg_norm) / SR
        print(
            f"{out_name:24s} dur={dur:.2f}s ch=1 sr=48000 PCM16 | "
            f"gain={applied_db:+.2f}dB | LUFS={final_lufs:.1f} TPK={final_tpk:.2f}dBTP LRA={final_lra:.1f}LU"
        )


if __name__ == "__main__":
    main()
