# BD-051 · Procedencia del acabado de Z3

`z3_visuals.glb` es un derivado de `assets/models/bd048/z3_visuals.glb` en `4f962b9` y del GLB `samples/bd049_z3_control_office/bd049_z3_control_office.glb` en `4e94108`. Para reproducirlo, ejecutar desde el proyecto:

```bash
blender -b -t 2 -P tools/bd051/upgrade_z3.py -- \
    "$PWD/assets/models/bd048/z3_visuals.glb" \
    ../BlackoutDispatch.BD-049/samples/bd049_z3_control_office/bd049_z3_control_office.glb \
    "$PWD/assets/models/bd051/z3_visuals.glb"
```

Las mallas de `metal_office_desk`, `cassette_player`, `binder_notebook`, `clipboard`, `desk_lamp_arm_01`, `drawer_cabinet`, `power_box_01`, `television_02`, `mounted_fluorescent_lights` e `industrial_wall_lamp` son la selección CC0 de Poly Haven incluida en BD-049. `Concrete034`, `Metal038` y `DiamondPlate008C` provienen de ambientCG bajo CC0. Los autores y hashes de los recursos fuente constan en `arte/bd-049:docs/BD049_ASSET_LICENSES_Y_HASHES.md`. Sus materiales y texturas se incorporaron desde ese commit. El resto de la procedencia figura en [BD-048](../bd048/PROCEDENCIA.md).
