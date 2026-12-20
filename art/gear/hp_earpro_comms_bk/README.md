# hp_earpro_comms_bk

Run from this directory with Blender 5.3

    blender -b --factory-startup --python-exit-code 1 -P build_hp_earpro_comms_bk.py

| Mesh | Triangles |
|---|---:|
| Head_Cups | 696 |
| Head_Band | 520 |
| Head_Mic | 232 |

After building the set, run gearkit_hparts2.py in Blender to check neighbouring slots. Use ../install_helmet_slots.luau with the prepared helmet and its rig.json in Studio.

Mount the Head pivot at EarPro. Apply any alternate slot rotation in rig.json locally after placement. Use Transparency on Head_Lens when present.
