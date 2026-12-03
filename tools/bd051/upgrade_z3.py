"""Keep the BD-048 room layout and replace selected visible parts from BD-049.

blender -b -t 2 -P tools/bd051/upgrade_z3.py -- BASE.glb SOURCE.glb OUTPUT.glb
"""
from pathlib import Path
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'bd048'))
from extract_z3 import IDENTITY, remap_parts, shift


MONITORS = (
    ('Console_CRT_Hero', 'Console_CRT_Hero_Screen', -4.60, -5.086),
    ('Console_CRT_01', 'Console_CRT_Screen_1', -2.794, -1.25),
    ('Console_CRT_02', 'Console_CRT_Screen_2', -2.784, -4.763),
)


def remove_old_details(name, minimum, maximum):
    x, y, z = ((a + b) / 2 for a, b in zip(minimum, maximum))
    if y < 1.50 and -5.02 < x < -3.06 and 3.30 < z < 4.65:
        return None
    if y < 1.50 and -6.25 < x < -4.65 and z > 5.25:
        return None
    if 0.27 < x < 0.74 and -3.60 < z < -3.23 and 0.83 < y < 1.57:
        return None
    if 0.90 < y < 1.48 and any(abs(x - mx) < 0.25 and abs(z - mz) < 0.32 for _, _, mx, mz in MONITORS):
        return None
    if y > 3.44 and any(abs(x - fx) < 0.25 and abs(z - fz) < 0.25 for fx, fz in [(-3.8,-1.4),(-3.8,3.2),(3.2,-1.4),(6.4,1.6)]):
        return None
    return IDENTITY


def trim(objects):
    names = {'Elena_Tape_Recorder', 'Desk_Lamp_AmberBulb', 'Elena_Folder_Stack',
             'AuxPanel_Button', 'AuxPanel_Screen', 'AuxPanel_LED_Amber', 'AuxPanel_LED_Green'} | {row[1] for row in MONITORS}
    drop = set()
    for obj in objects:
        if obj.name in names:
            drop.add(obj)
            drop.update(obj.children_recursive)
        elif obj.name in {'Z3_SteelStructures', 'Z3_HeavyRustProps', 'Z3_IndustrialBlue', 'Z3_RubberFurniture'}:
            remap_parts(obj, remove_old_details)
    for obj in drop:
        bpy.data.objects.remove(obj, do_unlink=True)


def main(base, source, output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=base)
    bpy.context.view_layer.update()
    trim(list(bpy.data.objects))
    original = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=source)
    bpy.context.view_layer.update()
    imported = {obj.name: obj for obj in set(bpy.data.objects) - original}
    targets = {
        'Elena_MetalDesk_CC0': shift(z=0.42),
        'Elena_CassettePlayer_CC0': shift(x=-0.38, z=0.02),
        'Elena_Clipboard_CC0': shift(x=-0.08, z=0.45),
        'Elena_Binder_CC0': shift(x=-0.20, z=0.85),
        'Elena_DeskLamp_CC0': shift(z=0.44),
        'Cabinet_South_01': IDENTITY, 'Cabinet_South_02': IDENTITY,
        'AuxB02_PowerBox_CC0': IDENTITY, 'AuxPanel_Screen': IDENTITY,
        'AuxPanel_Button': IDENTITY, 'AuxPanel_LED_Amber': IDENTITY, 'AuxPanel_LED_Green': IDENTITY,
        'WallLamp_B02Gallery': IDENTITY, 'WallLamp_WestEntry': IDENTITY, 'WallLamp_Z5NE': IDENTITY,
        'Z3_DiamondPlateWalkways': IDENTITY,
    }
    for index in range(1, 5):
        targets[f'FluoFixture_{index}'] = IDENTITY
    for model, screen, x, z in MONITORS:
        focus = imported[screen].matrix_world.translation
        transform = shift(x - focus.x, 1.12 - focus.z, z + focus.y)
        targets[model] = transform
        targets[screen] = transform
    selected = set()
    for name, transform in targets.items():
        obj = imported[name]
        obj.matrix_world = transform @ obj.matrix_world
        selected.update(obj.children_recursive)
        selected.add(obj)
    for obj in imported.values():
        if obj not in selected:
            bpy.data.objects.remove(obj, do_unlink=True)
    bpy.ops.export_scene.gltf(filepath=output, export_format='GLB', export_animations=False)


if __name__ == '__main__':
    main(*sys.argv[sys.argv.index('--') + 1:])
