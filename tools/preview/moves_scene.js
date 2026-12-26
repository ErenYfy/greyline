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
const camera = new THREE.PerspectiveCamera(70, W / H, 0.05, 2000);

const gun = await build(scene, models.gun), round = await build(scene, models.round), clip = await build(scene, models.clip);
const given = {};
for (const [id, meshes] of Object.entries(models.given || {})) given[id] = await build(scene, meshes);
const sleeve = new THREE.MeshStandardMaterial({ color: 0x474f38, roughness: 0.95 });
const block = () => {
  const ob = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), sleeve);
  ob.castShadow = ob.receiveShadow = true;
  ob.matrixAutoUpdate = false;
  scene.add(ob);
  return ob;
};
const arms = [block(), block(), block(), block()];
const bits = [];
const caseShape = new THREE.CylinderGeometry(0.018, 0.018, 0.16, 8);
const brassLook = new THREE.MeshStandardMaterial({ color: 0xc49c54, metalness: 0.9, roughness: 0.35 });
const cases = [];
const flash = new THREE.Mesh(new THREE.IcosahedronGeometry(0.16, 1), new THREE.MeshBasicMaterial({ color: 0xffd890, transparent: true, opacity: 0.85 }));
const flashLight = new THREE.PointLight(0xffc070, 0, 12);
scene.add(flash, flashLight);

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
  (f.bits || []).forEach((b, n) => {
    if (!bits[n]) (bits[n] = block()), (bits[n].material = new THREE.MeshStandardMaterial({ roughness: 0.95 }));
    bits[n].material.color.setHex(b.color);
    bits[n].matrix.copy(matrix(b.cframe)).scale(new THREE.Vector3(...b.size));
  });
  bits.forEach((ob, n) => (ob.visible = n < (f.bits || []).length));
  for (const [id, set] of Object.entries(given))
    for (const [name, ob] of Object.entries(set)) {
      ob.visible = !!f.given && f.given.id === id && (!f.given.core || f.given.core === name);
      if (ob.visible) ob.matrix.copy(matrix(f.given.at));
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
  flashLight.intensity = f.flash ? 14 : 0;
  flash.position.set(...data.muzzle).applyMatrix4(base);
  flashLight.position.copy(flash.position);
  view.quaternion.setFromEuler(new THREE.Euler(...(f.head || [f.climb, f.turned, f.roll]), "YXZ")).invert();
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
