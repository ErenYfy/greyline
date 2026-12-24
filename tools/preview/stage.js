// Loads the game's models into three.js, for the scenes that film them.
import * as THREE from "three";

const floats = (text) => new Float32Array(Uint8Array.from(atob(text), (c) => c.charCodeAt(0)).buffer);
const loader = new THREE.TextureLoader();
const pictures = {}, looks = {};
async function picture(file, colour) {
  const key = file + colour;
  pictures[key] ??= loader.loadAsync(file).then((t) => {
    t.colorSpace = colour ? THREE.SRGBColorSpace : THREE.NoColorSpace;
    t.anisotropy = 4;
    return t;
  });
  return pictures[key];
}
async function material(look) {
  const key = JSON.stringify(look);
  looks[key] ??= (async () => {
    const m = new THREE.MeshStandardMaterial({ side: THREE.DoubleSide });
    if (look.BaseColor) m.map = await picture(look.BaseColor, true);
    if (look.Normal) m.normalMap = await picture(look.Normal, false);
    if (look.Roughness) (m.roughnessMap = await picture(look.Roughness, false)), (m.roughness = 1);
    if (look.Metalness) (m.metalnessMap = await picture(look.Metalness, false)), (m.metalness = 1);
    m.onBeforeCompile = (s) => {
      // Separate grey pictures instead of one packed one.
      s.fragmentShader = s.fragmentShader
        .replace("#include <roughnessmap_fragment>", "float roughnessFactor = roughness;\n#ifdef USE_ROUGHNESSMAP\nroughnessFactor *= texture2D(roughnessMap, vRoughnessMapUv).r;\n#endif")
        .replace("#include <metalnessmap_fragment>", "float metalnessFactor = metalness;\n#ifdef USE_METALNESSMAP\nmetalnessFactor *= texture2D(metalnessMap, vMetalnessMapUv).r;\n#endif");
    };
    return m;
  })();
  return looks[key];
}
export async function build(scene, meshes) {
  const parts = {};
  for (const mesh of meshes) {
    const shape = new THREE.BufferGeometry();
    shape.setAttribute("position", new THREE.BufferAttribute(floats(mesh.points), 3));
    shape.setAttribute("normal", new THREE.BufferAttribute(floats(mesh.normals), 3));
    shape.setAttribute("uv", new THREE.BufferAttribute(floats(mesh.uv), 2));
    const ob = new THREE.Mesh(shape, await material(mesh.look));
    ob.castShadow = ob.receiveShadow = true;
    ob.matrixAutoUpdate = false;
    ob.frustumCulled = false;
    scene.add(ob);
    parts[mesh.name] = ob;
  }
  return parts;
}

// The game's twelve numbers of a place.
export const matrix = (c) => new THREE.Matrix4().set(c[3], c[4], c[5], c[0], c[6], c[7], c[8], c[1], c[9], c[10], c[11], c[2], 0, 0, 0, 1);
