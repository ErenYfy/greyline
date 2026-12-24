// The scene moves.js films: the gun, the plain arms and an empty field.
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";

const ask = new URLSearchParams(location.search);
const W = Number(ask.get("w")), H = Number(ask.get("h"));
const [data, models] = await Promise.all(["frames.json", "model.json"].map((f) => fetch(f).then((r) => r.json())));

const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
renderer.setSize(W, H);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.15;
document.body.append(renderer.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x9db4cf);
scene.fog = new THREE.Fog(0x9db4cf, 120, 600);
scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
scene.environmentIntensity = 0.55;
const sun = new THREE.DirectionalLight(0xfff2df, 3.2);
sun.position.set(-3, 6, 3);
sun.castShadow = true;
sun.shadow.mapSize.set(1024, 1024);
Object.assign(sun.shadow.camera, { left: -2.5, right: 2.5, top: 2.5, bottom: -2.5, near: 0.5, far: 14 });
sun.shadow.bias = -0.0008;
sun.shadow.normalBias = 0.01;
sun.target.position.set(0, -0.6, -1.4);
scene.add(sun, sun.target);
const ground = new THREE.Mesh(new THREE.PlaneGeometry(1500, 1500), new THREE.MeshStandardMaterial({ color: 0x6d6653, roughness: 1 }));
ground.rotation.x = -Math.PI / 2;
ground.position.y = -5;
const view = new THREE.Group(); // turns with the recoil of the view
view.add(ground);
// Something to see the view climb by.
for (const [x, z, w, h] of [[-26, -70, 14, 9], [20, -95, 22, 12], [4, -140, 9, 20], [-60, -120, 26, 10], [62, -110, 18, 14]]) {
  const wall = new THREE.Mesh(new THREE.BoxGeometry(w, h, 10), new THREE.MeshStandardMaterial({ color: 0x8a8578, roughness: 1 }));
  wall.position.set(x, -5 + h / 2, z);
  view.add(wall);
}
scene.add(view);
const camera = new THREE.PerspectiveCamera(70, W / H, 0.05, 2000);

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
async function build(meshes) {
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
const gun = await build(models.gun), round = await build(models.round), clip = await build(models.clip);
const sleeve = new THREE.MeshStandardMaterial({ color: 0x474f38, roughness: 0.95 });
const block = () => {
  const ob = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), sleeve);
  ob.castShadow = ob.receiveShadow = true;
  ob.matrixAutoUpdate = false;
  scene.add(ob);
  return ob;
};
const arms = [block(), block(), block(), block()];
const caseShape = new THREE.CylinderGeometry(0.018, 0.018, 0.16, 8);
const brassLook = new THREE.MeshStandardMaterial({ color: 0xc49c54, metalness: 0.9, roughness: 0.35 });
const cases = [];
const flash = new THREE.Mesh(new THREE.IcosahedronGeometry(0.16, 1), new THREE.MeshBasicMaterial({ color: 0xffd890, transparent: true, opacity: 0.85 }));
const flashLight = new THREE.PointLight(0xffc070, 0, 12);
scene.add(flash, flashLight);

const matrix = (c) => new THREE.Matrix4().set(c[3], c[4], c[5], c[0], c[6], c[7], c[8], c[1], c[9], c[10], c[11], c[2], 0, 0, 0, 1);
const pivot = new THREE.Matrix4().makeTranslation(...data.pivot).invert();
// A round lies along the barrel; its model stands on its base.
const lying = new THREE.Matrix4().makeRotationX(-Math.PI / 2);

window.count = data.frames.length;
window.draw = (i, small) => {
  const f = data.frames[i];
  const base = matrix(f.gun);
  for (const [name, ob] of Object.entries(gun)) {
    ob.visible = true;
    if (name === "Magazine") {
      ob.visible = !!f.magazine;
      if (f.magazine) ob.matrix.copy(matrix(f.magazine)).multiply(pivot);
    } else ob.matrix.copy(f.parts[name] ? base.clone().multiply(matrix(f.parts[name])) : base);
  }
  f.blocks.forEach((b, n) => arms[n].matrix.copy(matrix(b.cframe)).scale(new THREE.Vector3(...b.size)));
  const useClip = f.clip && Object.keys(clip).length > 0;
  for (const [set, on] of [[round, !useClip], [clip, useClip]])
    for (const ob of Object.values(set)) {
      ob.visible = !!f.round && on;
      if (f.round) ob.matrix.copy(matrix(f.round)).multiply(set === round ? lying : new THREE.Matrix4());
    }
  while (cases.length < f.brass.length) {
    const ob = new THREE.Mesh(caseShape, brassLook);
    ob.matrixAutoUpdate = false;
    scene.add(ob);
    cases.push(ob);
  }
  cases.forEach((ob, n) => ((ob.visible = n < f.brass.length), ob.visible && ob.matrix.copy(matrix(f.brass[n]))));
  flash.visible = f.flash;
  flashLight.intensity = f.flash ? 14 : 0;
  flash.position.set(...data.muzzle).applyMatrix4(base);
  flashLight.position.copy(flash.position);
  view.rotation.x = -f.climb;
  scene.background.setHex(0x9db4cf);
  camera.fov = f.fov;
  camera.updateProjectionMatrix();
  renderer.render(scene, camera);
  if (!small) return renderer.domElement.toDataURL("image/jpeg", 0.92);
  const sheet = document.createElement("canvas");
  (sheet.width = W), (sheet.height = H);
  const pen = sheet.getContext("2d");
  pen.drawImage(renderer.domElement, 0, 0);
  pen.font = "16px sans-serif";
  pen.fillStyle = "#ff0";
  pen.fillText(`${f.name} ${i}`, 8, 20);
  return sheet.toDataURL("image/jpeg", 0.9);
};
window.ready = true;
