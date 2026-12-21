"""Run in Blender 5.3 with -b --factory-startup --python-exit-code 1 -P."""
from pathlib import Path
from shutil import copyfile

dest = Path(__file__).resolve().parent
source = dest.with_name('hat_boonie')
variant = dest.name
script = (source / 'build_hat_boonie.py').read_text(encoding='utf-8-sig')

# Run the approved scene and atlas in memory. Skip export and rig generation.
scene, rest = script.split("file=str(root/(item+'.fbx'))")
studio = 'def mannequin():' + rest.split('def mannequin():')[1]
setup, atlas = scene.split('grain=rng.normal(size=X.shape)')
exec(setup)
root, item = dest, variant
# Consume the original print noise before replacing the dyes so grain stays aligned.
base[:] = rgb('a8946c')
for mask, dye in [(web,'917b55'), (metal,'89734d'), (mesh,'29241c'),
                  (cord,'927c57'), (lock,'846e49')]:
    base[mask] = rgb(dye)
grain = rng.normal(size=X.shape)
# The solid dyes already specify the final albedo before stitch and weave detail.
atlas = atlas.replace('base[~(metal|mesh|lock|cord|web)]*=np.array([.765,.785,.776])','')
atlas = atlas.replace('base[web]*=.735','')
exec(atlas)

for original, target in [('hat_boonie.fbx', item+'.fbx'), ('rig.json','rig.json')]:
    copyfile(source/original, root/target)
    assert (source/original).read_bytes() == (root/target).read_bytes()
for key in ('Normal', 'Metalness', 'Roughness'):
    approved = source/'textures_pbr'/f'hat_boonie_{key}.png'
    assert approved.read_bytes() == (root/maps[key]).read_bytes(), key
exec(studio)

# Centre the shorter worn views against the studio background.
out = root.parents[3]/'gear-refs'/f'compare_{item}.png'
if out.parent.is_dir():
    strip_pixels = np.ones((800,4000,4), dtype=np.float32)
    for i, view in enumerate(['34','34','front','left','back']):
        path = (root if i else source)/'previews'/f'preview_{view}.png'
        img = bpy.data.images.load(str(path))
        img.colorspace_settings.name = 'Non-Color'
        pixels = np.array(img.pixels[:], dtype=np.float32).reshape(-1,800,4)
        pad = (800-len(pixels))//2
        tile = strip_pixels[:,800*i:800*(i+1)]
        tile[:] = pixels[0,0]
        tile[pad:pad+len(pixels)] = pixels
    sheet = bpy.data.images.new('Comparison',4000,800,alpha=False)
    sheet.colorspace_settings.name = 'Non-Color'
    sheet.pixels.foreach_set(strip_pixels.ravel())
    sheet.filepath_raw = str(out)
    sheet.file_format = 'PNG'
    sheet.save()
