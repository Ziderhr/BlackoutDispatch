"""Select and reposition BD-047 mesh parts for the BD-046 collision shell.

blender -b -t 2 -P tools/bd048/extract_z3.py -- SOURCE.glb TARGET.glb
"""
import math
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector


def point(x, y, z):
    """Godot coordinates in Blender space."""
    return Vector((x, -z, y))


def shift(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(point(x, y, z))


def relocate(source, target):
    return Matrix.Translation(point(*target)) @ Matrix.Rotation(math.pi / 2, 4, 'Z') @ Matrix.Translation(-point(*source))


IDENTITY = Matrix.Identity(4)
CONSOLE = shift(x=-3.55, z=-1.55)
DESK = shift(z=-0.58)
CHAIR = shift(x=1.65, z=-0.25)
WINDOW = shift(x=0.65, z=3.35)
AUXILIARY = relocate((1.25, 1.35, -4.75), (0.50, 1.15, -3.40))
BREAKER = relocate((4.50, 1.44, -1.50), (4.50, 1.40, -2.50))
RECORDER = shift(x=-0.32, y=-0.005, z=-0.72)


def policy(name, minimum, maximum):
    x, y, z = (a + b for a, b in zip(minimum, maximum))
    x, y, z = x / 2, y / 2, z / 2
    if name in {'Z3_SteelStructures', 'Z3_HeavyRustProps', 'Z3_IndustrialBlue', 'Z3_RubberFurniture'}:
        if 1.20 < x < 1.41 and -4.96 < z < -4.54:
            return AUXILIARY
        if 1.39 <= x < 1.59 and -4.35 < z < 3.15 and (maximum[1] > 0.96 or minimum[1] >= 0.98):
            # The window stays on the south partition; internal door frames do not.
            if z < 1.42 and maximum[2] < 1.46:
                return WINDOW
            return None
        if y > 2.75 or x < -7.82 or x > 7.92 or abs(z) > 5.95:
            return IDENTITY
        if -1.88 < x < 1.36 and -4.37 < z < 0.94 and 0.17 < y < 1.57:
            return CONSOLE
        if -5.0 < x < -3.03 and 3.13 < z < 4.17 and name != 'Z3_HeavyRustProps':
            return CHAIR
        if -5.0 < x < -3.04 and 4.15 <= z < 5.14:
            return DESK
        if x < -4.6 and z > 5.14:
            return IDENTITY
        if x > 5.40 and z < -2.75:
            return IDENTITY
        if name == 'Z3_HeavyRustProps' and x < -0.7 and z > 5.90:
            return IDENTITY
        return None
    raise ValueError(name)


def remap_parts(obj, choose=policy):
    """Rebuild selected mesh islands while retaining face UVs across seams."""
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    bmesh.ops.transform(mesh, matrix=obj.matrix_world, verts=list(mesh.verts))
    bmesh.ops.remove_doubles(mesh, verts=list(mesh.verts), dist=0.00002)
    drop = []
    visited = set()
    for vert in mesh.verts:
        if vert in visited:
            continue
        chunk = [vert]
        visited.add(vert)
        for item in chunk:
            for edge in item.link_edges:
                neighbor = edge.other_vert(item)
                if neighbor not in visited:
                    visited.add(neighbor)
                    chunk.append(neighbor)
        coords = [(v.co.x, v.co.z, -v.co.y) for v in chunk]
        bounds = ([min(axis) for axis in zip(*coords)], [max(axis) for axis in zip(*coords)])
        transform = choose(obj.name, *bounds)
        if transform is None:
            drop.extend(chunk)
        elif transform != IDENTITY:
            bmesh.ops.transform(mesh, matrix=transform, verts=chunk)
    bmesh.ops.delete(mesh, geom=drop, context='VERTS')
    mesh.normal_update()
    mesh.to_mesh(obj.data)
    mesh.free()
    obj.matrix_world = IDENTITY


def nodes_below(obj):
    yield obj
    yield from obj.children_recursive


def main(source, target):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=source)
    bpy.context.view_layer.update()
    keep = set()
    groups = {
        'Breaker_V2_B02': BREAKER, 'B02_Lever_Pivot': BREAKER,
        'Elena_Tape_Recorder': RECORDER, 'Elena_Dossier_Open': DESK,
        'Elena_Folder_Stack': DESK, 'Desk_Lamp_AmberBulb': DESK,
        'Door_North_Pivot': IDENTITY, 'Door_West_Pivot': IDENTITY,
        'Z3_ObservationWindowGlass': WINDOW, 'Archive_Rack_SW': IDENTITY,
        'Sign_Aux_B02': AUXILIARY, 'Sign_B02_Pillar': shift(x=0.36, z=-1.14),
        'Sign_Z3_WestEntry': IDENTITY, 'Sign_Z3_Inside': IDENTITY,
        'Sign_Z5NE_North': IDENTITY, 'Sign_HV_Cage': IDENTITY,
        'Sign_Restricted_South': IDENTITY, 'Sign_Erebus_DeskWall': IDENTITY,
        'DoorSouth_Sealed_LED_Red': IDENTITY, 'UtilityBox_WestWall': IDENTITY,
        'UtilityBox_GallerySouth': IDENTITY, 'HangingLight_B02Gallery': IDENTITY,
        'Z3_CopperInsulators': IDENTITY, 'Z3_GratesAndCage': IDENTITY,
        'Z3_SlateGreenPipes': IDENTITY, 'Z3_PipeValves': IDENTITY,
        'Gallery_ToolCart_SE': IDENTITY, 'Gallery_OilCan': IDENTITY,
        'Gallery_Manhole': IDENTITY, 'Console_Radio_BD029': CONSOLE,
    }
    for obj in list(bpy.data.objects):
        if obj.name.startswith(('Console_CRT_', 'Console_Face_')):
            groups[obj.name] = CONSOLE
        elif obj.name.startswith('AuxPanel_'):
            groups[obj.name] = AUXILIARY
        elif obj.name.startswith('B02_Status_'):
            groups[obj.name] = BREAKER
        elif obj.name.startswith('Fluo_Tube_'):
            groups[obj.name] = IDENTITY
    for name, transform in groups.items():
        obj = bpy.data.objects[name]
        pose = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = transform @ pose
        keep.update(nodes_below(obj))
    for name in ('Z3_SteelStructures', 'Z3_HeavyRustProps', 'Z3_IndustrialBlue', 'Z3_RubberFurniture'):
        obj = bpy.data.objects[name]
        pose = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = pose
        remap_parts(obj)
        keep.add(obj)
    for obj in list(bpy.data.objects):
        if obj not in keep or obj.name.endswith('-convcolonly') or obj.name in {'BreakerIndicator', 'BreakerLeverPivot', 'BreakerLeverArm', 'BreakerLeverGrip'}:
            bpy.data.objects.remove(obj, do_unlink=True)
    bpy.ops.export_scene.gltf(filepath=target, export_format='GLB', export_animations=False)


if __name__ == '__main__':
    main(*sys.argv[sys.argv.index('--') + 1:])
