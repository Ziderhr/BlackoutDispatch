"""Run the real mission route while measuring frame times, CPU and peak RSS."""
import argparse
import os
from pathlib import Path
import resource
import subprocess
import time

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("project", type=Path)
parser.add_argument("log", type=Path)
parser.add_argument("route", choices=("direct", "explore"))
parser.add_argument("--headless", action="store_true")
args = parser.parse_args()
project = args.project.resolve(strict=True)
probe = Path(__file__).with_name("probe_mission.gd").resolve(strict=True)
log = args.log.resolve()
profile = log.with_suffix(".profile")
log.parent.mkdir(parents=True, exist_ok=True)

env = os.environ.copy()
for key in ("config", "cache", "data", "state"):
    env[f"XDG_{key.upper()}_HOME"] = str(profile / key)

platform = ["--headless"] if args.headless else ["--resolution", "960x540", "--position", "60,60"]
command = ["godot", "--path", str(project), "--audio-driver", "Dummy", *platform, "--script", str(probe), "--", args.route]
with log.open("x") as handle:
    started = time.monotonic()
    run = subprocess.run(command, stdout=handle, stderr=subprocess.STDOUT, env=env, timeout=150)
    elapsed = time.monotonic() - started
    usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    print(f"PERF elapsed_s={elapsed:.2f} user_s={usage.ru_utime:.2f} "
          f"system_s={usage.ru_stime:.2f} peak_rss_mib={usage.ru_maxrss / 1024:.1f}", file=handle)
print(log)
raise SystemExit(run.returncode)
