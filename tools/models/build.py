"""Builds every 3D model of the game with Blender's Python module:
    pip install bpy && python tools/models/build.py OUT_DIR [name filter]
then turn them into Godot meshes with tests/bake_models.gd."""
import os
import sys

import bpy  # noqa: F401  (loads bmesh and mathutils)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nature
import towers
import units

out = sys.argv[1]
want = sys.argv[2:] 
os.makedirs(out, exist_ok=True)
for mod in (towers, units, nature):
    for make in mod.ALL:
        m = make()
        if want and not any(m.name.startswith(w) for w in want):
            continue
        leafy = mod is nature
        m.save(os.path.join(out, m.name + ".mdl"), ao_rays=20 if leafy else 40, ao_dist=1.6 if leafy else 2.4)
