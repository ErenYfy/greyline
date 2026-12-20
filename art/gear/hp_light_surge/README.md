# Lumivane Surge Helmet Light

A flat FDE housing carries three forward optics, a ribbed top switch, a guarded side pad, a dark indicator lens and a rear paddle. The battery tube has a tethered black cap and a tone-on-tone Lumivane wordmark baked into the colour, normal and roughness maps.

The shape follows the [HL1 product photographs](https://www.surefire.com/hl1-helmetlight/) with the three-lens layout and top button specified for Surge. The rail shoe is fitted to the left channel of the Wrenfold Caiman Bump. Its contact point in rig.json is on the rail surface in Head-local metres. Divide by 0.28 for studs.

Run Blender 5.3 with `-b -t 10 --python-exit-code 1 -P build_hp_light_surge.py` from this folder. The script uses Pillow in the Python 3.13 user site and Arial Bold on Windows. The five Head meshes share four 1024 px maps. Only the worn previews include the helmet and mannequin.
