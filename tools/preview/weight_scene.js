// The scene for weight.luau: a gun in front of a head that moves through a street.
// town.json beside the frames is a piece of the map: one entry for each picture, its
// points, uv and baked light in one file. Without it there is a grid to see the speed by.
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { build, matrix } from "/stage.js";

const ask = new URLSearchParams(location.search);
const W = Number(ask.get("w")), H = Number(ask.get("h"));
const get = (file) => fetch(file).then((r) => (r.ok ? r.json() : null)).catch(() => null);
const [data, models, town] = await Promise.all(["frames.json", "model.json", "town.json"].map(get));
const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
renderer.setSize(W, H);
renderer.autoClear = false;
const HAZE = 0xa0a59c;
const world = new THREE.Scene();
world.background = new THREE.Color(HAZE);
world.fog = new THREE.Fog(HAZE, 25, 210);
if (town) {
  const loader = new THREE.TextureLoader();
  await Promise.all(town.map(async (one) => {
    if (one.clear) return;
    const raw = await fetch(one.bin).then((r) => r.arrayBuffer());
    const at = new Float32Array(raw, 0, one.n * 3), uv = new Float32Array(raw, one.n * 12, one.n * 2), light = new Uint8Array(raw, one.n * 20, one.n * 3);
    const look = new THREE.MeshBasicMaterial({ vertexColors: true, side: THREE.DoubleSide, alphaTest: one.alpha ? 0.4 : 0, color: new THREE.Color(...one.color) });
    if (one.map) {
      look.map = await loader.loadAsync(one.map);
      look.map.colorSpace = THREE.SRGBColorSpace;
      look.map.wrapS = look.map.wrapT = THREE.RepeatWrapping;
      look.map.anisotropy = 4;
    }
    // In pieces, so that what is out of view isn't drawn.
    const cells = new Map();
    for (let t = 0; t < one.n; t += 3) {
      const key = Math.floor(at[t * 3] / 40) + "," + Math.floor(at[t * 3 + 2] / 40);
      if (!cells.has(key)) cells.set(key, []);
      cells.get(key).push(t, t + 1, t + 2);
    }
    const all = { position: new THREE.BufferAttribute(at, 3), uv: new THREE.BufferAttribute(uv, 2), color: new THREE.BufferAttribute(light, 3, true) };
    for (const list of cells.values()) {
      const shape = new THREE.BufferGeometry();
      for (const [name, held] of Object.entries(all)) {
        const small = new held.array.constructor(list.length * held.itemSize);
        list.forEach((v, i) => { for (let k = 0; k < held.itemSize; k++) small[i * held.itemSize + k] = held.array[v * held.itemSize + k]; });
        shape.setAttribute(name, new THREE.BufferAttribute(small, held.itemSize, held.normalized));
      }
      const ob = new THREE.Mesh(shape, look);
      ob.matrixAutoUpdate = false;
      world.add(ob);
    }
  }));
} else {
  world.add(new THREE.GridHelper(600, 300, 0x555555, 0x777777));
}
// The gun and the arms, always in front.
const hands = new THREE.Scene();
hands.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
hands.environmentIntensity = 0.42;
hands.add(new THREE.HemisphereLight(0xd4d8c8, 0x5a564a, 1.1));
const sun = new THREE.DirectionalLight(0xe8ead8, 1.1);
sun.position.set(-3, 6, 3);
hands.add(sun);
const gun = await build(hands, models.gun), cloth = await build(hands, models.sleeves || []);
const pivot = new THREE.Matrix4().makeTranslation(...data.pivot).invert();
const eye = new THREE.PerspectiveCamera(70, W / H, 0.1, 400), near = new THREE.PerspectiveCamera(70, W / H, 0.05, 20);
eye.matrixAutoUpdate = false;
const sheet = Object.assign(document.createElement("canvas"), { width: W, height: H });

window.count = data.frames.length;
window.draw = (i) => {
  const f = data.frames[i];
  const base = matrix(f.gun);
  for (const [name, ob] of Object.entries(gun)) {
    if (name === "Magazine") {
      ob.visible = !!f.magazine;
      if (f.magazine) ob.matrix.copy(matrix(f.magazine)).multiply(pivot);
    } else ob.matrix.copy(f.parts[name] ? base.clone().multiply(matrix(f.parts[name])) : base);
  }
  for (const ob of Object.values(cloth)) ob.visible = false;
  for (const p of f.sleeves)
    if (cloth[p.name]) (cloth[p.name].visible = true), cloth[p.name].matrix.copy(matrix(p.cframe)).scale(new THREE.Vector3(...p.size));
  eye.matrix.copy(matrix(f.camera));
  eye.matrixWorldNeedsUpdate = true;
  for (const c of [eye, near]) (c.fov = f.fov), c.updateProjectionMatrix();
  renderer.clear();
  renderer.render(world, eye);
  renderer.clearDepth();
  renderer.render(hands, near);
  const pen = sheet.getContext("2d");
  pen.drawImage(renderer.domElement, 0, 0);
  return sheet.toDataURL("image/jpeg", 0.92);
};
window.ready = true;
