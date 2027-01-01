// The scene for legs.luau: walls to get over, seen from the player's head.
import * as THREE from "three";
import { matrix } from "/stage.js";

const ask = new URLSearchParams(location.search);
const W = Number(ask.get("w")), H = Number(ask.get("h"));
const data = await fetch("frames.json").then((r) => r.json());
const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
renderer.setSize(W, H);
renderer.toneMapping = THREE.ACESFilmicToneMapping;
const scene = new THREE.Scene();
scene.background = new THREE.Color(0x9db4cf);
scene.fog = new THREE.Fog(0x9db4cf, 80, 400);
scene.add(new THREE.HemisphereLight(0xdfe8f2, 0xa09880, 3));
const sun = new THREE.DirectionalLight(0xfff2df, 2.6);
sun.position.set(-3, 6, 4);
scene.add(sun);

// A drawn grid, two studs wide, to see the speed by.
const pen = Object.assign(document.createElement("canvas"), { width: 128, height: 128 }).getContext("2d");
pen.fillStyle = "#8b8676";
pen.fillRect(0, 0, 128, 128);
pen.strokeStyle = "#6c6758";
pen.lineWidth = 5;
pen.strokeRect(0, 0, 128, 128);
const box = (at, size, color, tiled) => {
  const map = tiled ? new THREE.CanvasTexture(pen.canvas) : null;
  if (map) {
    map.wrapS = map.wrapT = THREE.RepeatWrapping;
    map.anisotropy = 8;
    map.repeat.set(size[0] / 2, Math.max(size[1], size[2] > 100 ? size[2] : 0) / 2);
  }
  const ob = new THREE.Mesh(new THREE.BoxGeometry(...size), new THREE.MeshStandardMaterial({ color, map, roughness: 1 }));
  ob.position.set(...at);
  scene.add(ob);
  return ob;
};
data.boxes.forEach((b, i) => box(b.at, b.size, i ? 0xd8c8b4 : 0xffffff, true));
for (const [x, z, h] of [[-45, -40, 14], [48, -70, 18], [-50, -110, 12], [46, -150, 20], [-20, -190, 24], [25, -210, 16]]) box([x, h / 2, z], [14, h, 14], 0x8a8578, true);

const camera = new THREE.PerspectiveCamera(70, W / H, 0.05, 1000);
camera.matrixAutoUpdate = false;
const arms = [0, 1].map(() => {
  const ob = box([0, 0, 0], [1, 1, 1], 0x474f38, false);
  ob.matrixAutoUpdate = false;
  return ob;
});
const sheet = Object.assign(document.createElement("canvas"), { width: W, height: H });
const ink = sheet.getContext("2d");
window.count = data.frames.length;
window.draw = (i) => {
  const f = data.frames[i];
  camera.matrix.copy(matrix(f.camera));
  camera.matrixWorldNeedsUpdate = true;
  arms.forEach((ob, n) => {
    ob.visible = n < f.blocks.length;
    if (ob.visible) ob.matrix.copy(matrix(f.blocks[n].cframe)).scale(new THREE.Vector3(...f.blocks[n].size));
  });
  renderer.render(scene, camera);
  ink.drawImage(renderer.domElement, 0, 0);
  ink.font = "18px sans-serif";
  ink.fillStyle = "#fff";
  ink.fillText(`${f.name}   ${f.speed.toFixed(1)} studs/s   breath ${Math.round(f.breath)}`, 14, 26);
  return sheet.toDataURL("image/jpeg", 0.92);
};
window.ready = true;
