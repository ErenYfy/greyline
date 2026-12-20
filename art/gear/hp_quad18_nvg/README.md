# Quad-18 NVG with mount

The black receiver clips into the forehead shroud. A hinged arm and sliding shoe carry the tan power bridge and two shared blue eyecups. The inner barrels face forward and the outer pair angle out by 22 degrees. Each barrel runs 0.35 studs from its root to the glass. The ribbed focus grips span 0.22 studs, the body 0.25 and the flared shoulders 0.286.

The finish is clean molded polymer with fine grain. Product photos show an identification label on the bridge without a discernible maker logo, so the accessory is unbranded.

The FBX contains one raised accessory. Keep Head_Base fixed and rotate the four moving meshes in rig.json by -126 degrees around the Head-local X pivot to lower it. Divide metres by 0.28 for studs. All five meshes share four 1024 px maps in textures_pbr.

Run Blender 5.3 with `-b -t 8 -P build_hp_quad18_nvg.py` to regenerate the FBX, maps, metadata, documentation and six previews. The helmet and mannequin appear only in worn previews. The hinge travel and hidden surfaces are inferred.
