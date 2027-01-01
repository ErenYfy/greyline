// The scene moves.js films: the gun, the plain arms and an empty field.
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { build, matrix } from "/stage.js";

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
// A picture of the real street instead, far away and a bit larger than the view.
const behind = await new THREE.TextureLoader().loadAsync("behind.png").catch(() => null);
if (behind) {
  view.clear();
  behind.colorSpace = THREE.SRGBColorSpace;
  const FAR = 100, tall = 2 * FAR * Math.tan((70 * Math.PI) / 360) * 1.2;
  const wall = new THREE.Mesh(
    new THREE.PlaneGeometry((tall * behind.image.width) / behind.image.height, tall),
    new THREE.MeshBasicMaterial({ map: behind, toneMapped: false, fog: false }),
  );
  wall.position.z = -FAR;
  view.add(wall);
  // Its light: overcast, from above.
  sun.intensity = 1.1;
  sun.color.setHex(0xe8ead8);
  scene.environmentIntensity = 0.42;
  scene.add(new THREE.HemisphereLight(0xd4d8c8, 0x5a564a, 1.1));
}
const camera = new THREE.PerspectiveCamera(70, W / H, 0.05, 2000);

const gun = await build(scene, models.gun), round = await build(scene, models.round), clip = await build(scene, models.clip);
const given = {};
for (const [id, meshes] of Object.entries(models.given || {})) given[id] = await build(scene, meshes);
// Parts that were put on the gun, each at its place.
const fitted = [];
for (const part of Object.values(data.fitted || {}))
  for (const [name, ob] of Object.entries(await build(scene, models.fitted[part.id]))) {
    const at = matrix(part.at);
    if (name === "SightFront") at.multiply(new THREE.Matrix4().makeTranslation(0, 0, -part.stretch));
    if (!part.without[name]) fitted.push([ob, at, part.id.startsWith("mag_")]);
    else ob.visible = false;
  }
const sleeve = new THREE.MeshStandardMaterial({ color: 0x474f38, roughness: 0.95 });
const block = () => {
  const ob = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), sleeve);
  ob.castShadow = ob.receiveShadow = true;
  ob.matrixAutoUpdate = false;
  scene.add(ob);
  return ob;
};
const cloth = await build(scene, models.sleeves || []);
const dressed = Object.keys(cloth).length > 0;
const arms = [block(), block(), block(), block()];
const bits = [];
const brick = new THREE.BoxGeometry(1, 1, 1), coin = new THREE.CylinderGeometry(0.5, 0.5, 1, 32);
const caseShape = new THREE.CylinderGeometry(0.018, 0.018, 0.16, 8);
const brassLook = new THREE.MeshStandardMaterial({ color: 0xc49c54, metalness: 0.9, roughness: 0.35 });
const cases = [];
const glow = Object.assign(document.createElement("canvas"), { width: 128, height: 128 }).getContext("2d");
const heat = glow.createRadialGradient(64, 64, 0, 64, 64, 64);
[[0, "#fffbe8"], [0.15, "#ffe2a0"], [0.4, "#c8641e88"], [1, "#00000000"]].forEach(([at, tone]) => heat.addColorStop(at, tone));
glow.fillStyle = heat;
glow.beginPath(); // a star of gas: long and short points
for (let i = 0; i < 20; i++) {
  const far = i % 2 ? 14 : [64, 38, 50, 30, 58][(i / 2) % 5];
  glow.lineTo(64 + far * Math.cos((i * Math.PI) / 10), 64 + far * Math.sin((i * Math.PI) / 10));
}
glow.fill();
const flash = new THREE.Sprite(new THREE.SpriteMaterial({ map: new THREE.CanvasTexture(glow.canvas), blending: THREE.AdditiveBlending, depthWrite: false, toneMapped: false }));
flash.scale.setScalar(1.1);
const flashLight = new THREE.PointLight(0xffc070, 0, 12);
scene.add(flash, flashLight);

const pivot = new THREE.Matrix4().makeTranslation(...data.pivot).invert();
// A round lies along the barrel; its model stands on its base.
const lying = new THREE.Matrix4().makeRotationX(-Math.PI / 2);

// What pain and fear do to the picture: client/Health/Screen and Effects/Nerves.
const flat = Object.assign(document.createElement("canvas"), { width: W, height: H });
function hurt(picture, f) {
  const edges = f.edges || [], fear = f.dark || 0;
  if (Math.max(fear, f.grey || 0, ...edges, 0) < 0.004) return picture;
  const pen = flat.getContext("2d");
  pen.filter = `saturate(${1 - (f.grey || 0)}) blur(${((f.blur || 0) * H) / 1080}px)`;
  pen.drawImage(picture, 0, 0);
  pen.filter = "none";
  const strip = (side, wide, strong, stops) => {
    const [x, y] = [[0, 0], [W, 0], [0, 0], [0, H]][side];
    const [u, v] = [[wide * W, 0], [W - wide * W, 0], [0, wide * H], [0, H - wide * H]][side];
    const fade = pen.createLinearGradient(x, y, side < 2 ? u : 0, side < 2 ? 0 : v);
    for (const [at, share] of stops) fade.addColorStop(at, `rgba(12,11,11,${strong * share})`);
    pen.fillStyle = fade;
    pen.fillRect(0, 0, W, H);
  };
  for (let side = 0; side < 4; side++) {
    strip(side, side < 2 ? 0.28 : 0.32, Math.min(0.92, edges[side] || 0), [[0, 1], [1, 0]]);
    strip(side, 0.36, fear, [[0, 1], [0.45, 0.38], [1, 0]]);
  }
  return flat;
}

window.count = data.frames.length;
window.draw = (i, small) => {
  const f = data.frames[i];
  const base = matrix(f.gun);
  const big = new THREE.Vector3(1, 1, 1).multiplyScalar(f.size || 1);
  for (const [name, ob] of Object.entries(gun)) {
    ob.visible = !Object.values(data.off || {}).includes(name);
    if (name === "Magazine") {
      ob.visible = !!f.magazine && !fitted.some((part) => part[2]); // a fitted one takes its place
      if (f.magazine) ob.matrix.copy(matrix(f.magazine)).multiply(pivot).scale(big);
    } else ob.matrix.copy(f.parts[name] ? base.clone().multiply(matrix(f.parts[name])) : base).scale(big).multiply((data.moved || {})[name] ? matrix(data.moved[name]) : new THREE.Matrix4());
  }
  for (const [ob, at, loaded] of fitted) {
    ob.visible = !loaded || !!f.magazine;
    if (ob.visible) ob.matrix.copy(loaded ? matrix(f.magazine).multiply(pivot) : base).scale(big).multiply(at);
  }
  f.blocks.forEach((b, n) => arms[n].matrix.copy(matrix(b.cframe)).scale(new THREE.Vector3(...b.size)));
  // Under the sleeve only its open ends show, as in the game.
  if (dressed) arms.forEach((ob) => ob.material.color.setHex(0x3a3b30));
  for (const ob of Object.values(cloth)) ob.visible = false;
  for (const p of f.sleeves || [])
    if (cloth[p.name]) (cloth[p.name].visible = true), cloth[p.name].matrix.copy(matrix(p.cframe)).scale(new THREE.Vector3(...p.size));
  (f.bits || []).forEach((b, n) => {
    if (!bits[n]) (bits[n] = block()), (bits[n].material = new THREE.MeshStandardMaterial({ roughness: 0.95 }));
    bits[n].geometry = b.round ? coin : brick;
    bits[n].material.color.setHex(b.color);
    bits[n].matrix.copy(matrix(b.cframe)).scale(new THREE.Vector3(...b.size));
  });
  bits.forEach((ob, n) => (ob.visible = n < (f.bits || []).length));
  for (const [id, set] of Object.entries(given))
    for (const [name, ob] of Object.entries(set)) {
      ob.visible = !!f.given && f.given.id === id && (!f.given.core || f.given.core === name);
      if (ob.visible) ob.matrix.copy(matrix(f.given.at)).scale(new THREE.Vector3(1, 1, 1).multiplyScalar(f.given.size || 1));
    }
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
  flash.material.rotation = i * 1.7;
  flashLight.intensity = f.flash ? 14 : 0;
  flash.position.set(...data.muzzle).applyMatrix4(base);
  flashLight.position.copy(flash.position);
  view.quaternion.setFromEuler(new THREE.Euler(...(f.head || [f.climb, f.turned, f.roll]), "YXZ")).invert();
  view.position.y = (f.sunk || 0) * 9; // the picture is far off, a floor would be near
  scene.background.setHex(0x9db4cf);
  camera.fov = f.fov;
  camera.updateProjectionMatrix();
  renderer.render(scene, camera);
  if (!small) return hurt(renderer.domElement, f).toDataURL("image/jpeg", 0.92);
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
