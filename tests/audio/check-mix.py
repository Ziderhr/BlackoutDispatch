"""Measure the PCM produced by probe_mix.gd using FFmpeg's oversampled EBU R128 peak."""
from pathlib import Path
import math
import re
import subprocess
import sys

pcm_dir = Path(sys.argv[1])
mix_log = Path(sys.argv[2]).read_text()
rate = re.search(r"AUDIO rate=(\d+)", mix_log).group(1)
measures = {
    match[0]: tuple(float(value) for value in match[1:])
    for match in re.findall(r"^PCM (\S+) frames=\d+ dBFS=(\S+) RMS=(\S+) discarded=(\d+)$", mix_log, re.M)
}


def true_peak(name: str) -> float:
    command = [
        "ffmpeg", "-hide_banner", "-f", "f32le", "-ar", rate, "-ac", "2",
        "-i", str(pcm_dir / (name + ".f32")), "-af", "ebur128=peak=true", "-f", "null", "-",
    ]
    output = subprocess.run(command, capture_output=True, text=True, check=True).stderr
    peak = float(re.findall(r"Peak:\s+(-?[\d.]+) dBFS", output)[-1])
    print(f"{name} {peak:+.1f} dBTP")
    return peak


assert measures and all(discarded == 0 for _, _, discarded in measures.values())
for audible, muted in [
    ("single_sfx", "sfx_zero"),
    ("Ambient_Layer", "Ambient_Layer_zero"),
    ("Radio_Static", "Radio_Static_zero"),
    ("extraction_sfx_on", "extraction_sfx_zero"),
]:
    assert measures[audible][1] > -55.0, audible
    assert measures[muted][0] < -95.0, muted

for mix in ["integrated_default", "integrated_max"]:
    assert measures[mix + "_wet"][1] > -55.0, mix
    assert math.isclose(measures[mix + "_pre"][1], measures[mix + "_post"][1], abs_tol=1.0), mix
    assert true_peak(mix + "_post") <= -1.0, mix

assert true_peak("stress_pre") > 0.0
assert true_peak("stress_bypass") > 0.0
assert true_peak("stress_post") <= -1.0
print("MIX_RESULT failures=0")
