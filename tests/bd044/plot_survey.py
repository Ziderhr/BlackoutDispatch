"""Renderiza el levantamiento del blockout generado por probe_survey.gd."""

import argparse
import json

import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle


def plot(survey, output):
    fig, (context, detail) = plt.subplots(
        1, 2, figsize=(13, 8), width_ratios=(1, 1.22), layout="constrained"
    )
    fig.suptitle("The Grid · levantamiento del blockout BD-044", fontweight="bold")

    for ax in (context, detail):
        ax.set_aspect("equal")
        ax.set_xlabel("Este · X de Godot (m)")
        ax.set_ylabel("Norte · −Z de Godot (m)")
        ax.grid(alpha=0.18)
        ax.set_axisbelow(True)
        for x, z, width, depth in survey["navigation_rects_xz"]:
            ax.add_patch(Rectangle((x, -z-depth), width, depth,
                                   facecolor="#e2ebf3", edgecolor="#94aebf", linewidth=0.6))
        for box in survey["geometry_boxes"].values():
            x, y, z = box["center_xyz_m"]
            width, height, depth = box["size_local_m"]
            # Sección a 1,0 m con los muros y coberturas que la atraviesan.
            if y - height / 2 <= 1 <= y + height / 2 and abs(box["yaw_deg"]) < 0.001:
                ax.add_patch(Rectangle((x-width/2, -z-depth/2), width, depth,
                                       facecolor="#333e48", zorder=3))

    ox, _, oz = survey["provisional_datum_xyz_m"]
    context.add_patch(Rectangle((ox, -oz), 64, 50, fill=False, linestyle="--",
                                edgecolor="#9b5165", linewidth=1.6))
    x, _, z = survey["floor"]["center_xyz_m"]
    width, _, depth = survey["floor"]["size_m"]
    context.add_patch(Rectangle((x-width/2, -z-depth/2), width, depth,
                                fill=False, linewidth=1.2, edgecolor="#427654"))
    context.annotate("Marco provisional de 64 × 50 m\n(sin cotas BD-040)", (0, -23),
                     ha="center", color="#80374b")
    context.annotate("Piso de 40 × 40 m", (0, -18.8), ha="center", color="#34583c")
    context.set(xlim=(-35, 35), ylim=(-30, 27), title="Envolvente y piso del prototipo")

    routes = survey["routes"]
    for group, color, style, label in [
        (("z0_to_z1", "z1_to_a", "a_to_b", "b_to_generators"), "#0c547e", "-", "Eje de misión"),
        (("a_to_aux",), "#0c547e", "-", None),
        (("reception_to_cabin", "b_to_incident"), "#885800", ":", "Desvíos de exploración"),
        (("b_to_exit_open",), "#387043", "--", "Z5 con compuerta abierta"),
    ]:
        for index, key in enumerate(group):
            points = routes[key]["points_xyz_m"]
            detail.plot([p[0] for p in points], [-p[2] for p in points], linestyle=style,
                        color=color, linewidth=2, label=label if index == 0 else None, zorder=4)
    points = {
        "BreakerHallway": ("B-01", (-26, 7)), "B02Auxiliary": ("Auxiliar", (-30, 6)),
        "Breaker": ("B-02", (-10, 12)), "RadioRecord": ("Cabina", (8, -8)),
        "IncidentRecord": ("Registro Z2", (-28, 6)), "SliceGate": ("Compuerta", (1, -18)),
        "ExtractionZone": ("Extracción", (8, 7)),
    }
    for key, (name, offset) in points.items():
        x, _, z = survey["anchors"][key]["xyz_m"]
        detail.scatter(x, -z, s=20, color="#722644", zorder=5)
        detail.annotate(name, (x, -z), xytext=offset, textcoords="offset points",
                        fontsize=9, zorder=6)
    detail.set(xlim=(-15, 19), ylim=(-16, 21), title="Regiones manuales, conexiones y objetivos")
    detail.legend(loc="lower right", fontsize=8, framealpha=0.95)
    fig.savefig(output, dpi=180)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("survey")
    parser.add_argument("output")
    args = parser.parse_args()
    with open(args.survey, encoding="utf-8") as source:
        plot(json.load(source), args.output)
