// The scene crowd.py films: enemies in peace round a burning drum at night, on
// their round, or at a cupboard. Everything around them is only a stand-in.
import * as THREE from "three";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { build, matrix } from "/stage.js";

const ask = new URLSearchParams(location.search);
const W = Number(ask.get("w")), H = Number(ask.get("h"));
const [data, models] = await Promise.all(["frames.json", "model.json"].map((f) => fetch(f).then((r) => r.json())));
const yard = data.scene === "foreman";
const camp = data.scene === "night", clash = data.scene === "clash";
// A real room of the town: room/ beside the frames, made by room.py.
const habits = data.scene === "crew" || data.scene === "wary" || data.scene === "bomb" || data.scene === "toss" || data.scene === "pinned" || data.scene === "around";
const beds = data.scene === "beds";
const night = data.scene === "fire" || camp || yard || beds, indoors = data.scene === "search";
const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
renderer.setSize(W, H);
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = night ? 1.15 : 1;
document.body.append(renderer.domElement);
const camera = new THREE.PerspectiveCamera(30, W / H, 0.1, 600);
const scene = new THREE.Scene();
const air = night ? 0x07090d : indoors ? 0x2b2824 : 0x9aa3a6;
scene.background = new THREE.Color(air);
scene.fog = new THREE.Fog(air, night ? 25 : 45, night ? 120 : 190);
scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
scene.environmentIntensity = night ? 0.06 : indoors ? 0.22 : 0.6;

let seed = 7;
const roll = () => (seed = (seed * 48271) % 2147483647) / 2147483647;

// Stones or bricks: a picture of rows with joints.
function rows(wide, high, base, joint, spread, repeat) {
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = 512;
  const pen = canvas.getContext("2d");
  pen.fillStyle = joint;
  pen.fillRect(0, 0, 512, 512);
  for (let y = 0, r = 0; y < 512; y += high, r++)
    for (let x = r % 2 ? -wide / 2 : 0; x < 512; x += wide) {
      const by = 1 + (roll() - 0.5) * spread;
      pen.fillStyle = `rgb(${base.map((c) => Math.round(c * by)).join()})`;
      pen.beginPath();
      pen.roundRect(x + 2, y + 2, wide - 4, high - 4, 5);
      pen.fill();
    }
  const picture = new THREE.CanvasTexture(canvas);
  picture.wrapS = picture.wrapT = THREE.RepeatWrapping;
  picture.repeat.set(...repeat);
  picture.anisotropy = 8;
  picture.colorSpace = THREE.SRGBColorSpace;
  return new THREE.MeshStandardMaterial({ map: picture, bumpMap: picture, bumpScale: 1.5, roughness: 0.95 });
}
function box(x, y, z, w, h, d, material) {
  const ob = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), material);
  ob.position.set(x, y, z);
  ob.castShadow = ob.receiveShadow = true;
  scene.add(ob);
  return ob;
}
const paint = (color, roughness = 0.85, more = {}) => new THREE.MeshStandardMaterial({ color, roughness, ...more });

const planks = indoors && rows(512, 42, [104, 80, 58], "#2a2018", 0.35, [20, 20]);
const floor = new THREE.Mesh(new THREE.PlaneGeometry(300, 300), indoors ? planks : rows(64, 43, [104, 100, 92], "#4a463e", 0.4, [44, 44]));
floor.rotation.x = -Math.PI / 2;
floor.receiveShadow = true;
if (!beds) scene.add(floor);

let flames = [], glow, open = [];
let hung;
if (beds) {
  const parts = await (await fetch("room/room.json")).json(), all = await (await fetch("room/room.bin")).arrayBuffer();
  const load = new THREE.TextureLoader();
  for (const [name, p] of Object.entries(parts)) {
    const n = new Float32Array(all, p.off, p.verts * 11), shape = new THREE.BufferGeometry(), all_ = new THREE.InterleavedBuffer(n, 11);
    for (const [what, size, at] of [["position", 3, 0], ["normal", 3, 3], ["uv", 2, 6], ["color", 3, 8]])
      shape.setAttribute(what, new THREE.InterleavedBufferAttribute(all_, size, at));
    shape.setIndex(new THREE.BufferAttribute(new Uint32Array(all, p.off + p.verts * 44, p.tris * 3), 1));
    const look = new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.9, side: THREE.DoubleSide });
    for (const [slot, file] of [["map", p.Color], ["normalMap", p.Normal]]) if (file) {
      const t = await load.loadAsync(file);
      t.wrapS = t.wrapT = THREE.RepeatWrapping, t.flipY = false, t.anisotropy = 8;
      if (slot === "map") t.colorSpace = THREE.SRGBColorSpace;
      look[slot] = t;
    }
    if (name === "glass") look.transparent = true, look.opacity = 0.12;
    const ob = new THREE.Mesh(shape, look);
    ob.castShadow = name !== "glass", ob.receiveShadow = true;
    scene.add(ob);
  }
  const moon = new THREE.SpotLight(0x9db4dc, 1500, 90, 0.5, 0.4, 1.6);
  moon.position.set(22, 15, 132), moon.target.position.set(-9, 1, 138);
  moon.castShadow = true, moon.shadow.mapSize.set(2048, 2048), moon.shadow.normalBias = 0.05;
  scene.add(moon, moon.target);
  scene.environmentIntensity = Number(ask.get("light") || 0.3);
} else if (yard) {
  const boards = rows(512, 46, [84, 68, 54], "#1c1611", 0.35, [10, 3]), wood = rows(512, 100, [92, 74, 54], "#201811", 0.3, [1, 1]);
  const beam = paint(0x4a3a2c), iron = paint(0x3b3632, 0.7, { metalness: 0.4 });
  box(0, 8, 7, 120, 16, 1, boards), box(0, 9.4, 1.6, 120, 0.25, 9.6, paint(0x4c4742, 0.8, { metalness: 0.3 }));
  for (let x = -48; x <= 60; x += 12) box(x, 4.6, -2.6, 0.5, 9.2, 0.5, beam), box(x, 8.9, 1.6, 0.4, 0.6, 9, beam);
  box(0, 8.75, 0, 120, 0.5, 0.45, beam);
  for (const x of [-26, 30]) box(x, 4.4, 6.35, 8, 8.8, 0.3, paint(0x3c4638));
  box(-14.5, 1.8, -4.5, 5, 3.6, 3, wood), box(22, 1.8, -7.5, 4, 3.6, 3, wood);
  box(12.75, 3.5, -3.75, 5.5, 7, 3.5, wood), box(12.75, 7.1, -3.75, 5.9, 0.3, 3.9, beam);
  for (const z of [-20, -24.6]) box(0, 0.25, z, 280, 0.45, 0.3, iron);
  for (let x = -100; x < 100; x += 3.2) box(x, 0.06, -22.3, 1.1, 0.14, 8, beam);
  hung = new THREE.Group();
  hung.position.set(0, 3.7 + 4.9, 0);
  for (const p of data.iron) {
    const ob = new THREE.Mesh(new THREE.BoxGeometry(...p.size), paint(new THREE.Color().setRGB(...p.colour, THREE.SRGBColorSpace), 0.55, { metalness: 0.5 }));
    ob.position.set(p.at[0], p.at[1] - 4.9, p.at[2]);
    ob.castShadow = ob.receiveShadow = true;
    hung.add(ob);
  }
  scene.add(hung);
  // An army lamp that still burns.
  const army = new THREE.PointLight(0xffcf98, 70, 46, 1.5);
  army.position.set(-7, 8.2, -1), army.castShadow = true, army.shadow.normalBias = 0.06;
  scene.add(army);
  const moon = new THREE.DirectionalLight(0x8fa6cc, 1.7);
  moon.position.set(-26, 30, -34);
  scene.add(moon);
} else if (night) {
  const brick = rows(64, 28, [98, 74, 62], "#4a443c", 0.45, [8, 2]);
  box(-14, 7, 24, 60, 14, 1, brick);
  for (const x of [-30, -18, 2, 12]) box(x, 8, 23.4, 4, 5, 0.3, paint(0x0c0e12, 0.3));
  for (const x of [-30, -18, 2, 12]) box(x, 5.2, 23.2, 4.8, 0.5, 0.9, paint(0x6b665c));
  const wood = rows(512, 100, [98, 78, 54], "#221a12", 0.3, [1, 1]);
  box(-4.6, 1.3, 7.4, 2.6, 2.6, 2.6, wood).rotation.y = 0.5;
  box(-7, 0.9, 9.2, 1.8, 1.8, 3.2, wood).rotation.y = -0.3;
  const rust = paint(0x6a4632, 0.9, { side: THREE.DoubleSide, metalness: 0.2 });
  const shape = [[1.02, 0], [1.02, 0.95], [1.1, 1.02], [1.02, 1.1], [1.02, 2.05], [1.1, 2.12], [1.02, 2.2], [1.02, 3.1], [1.08, 3.16], [0.98, 3.16], [0.98, 0.1]];
  const drum = new THREE.Mesh(new THREE.LatheGeometry(shape.map((p) => new THREE.Vector2(...p)), 32), rust);
  drum.castShadow = false;
  drum.receiveShadow = true;
  scene.add(drum);
  for (let i = 0; i < 9; i++) {
    const a = i * 0.7, hole = new THREE.Mesh(new THREE.CircleGeometry(0.12, 10), new THREE.MeshBasicMaterial({ color: 0xff7a22 }));
    hole.position.set(1.035 * Math.sin(a), i % 2 ? 0.6 : 1.55, 1.035 * Math.cos(a));
    hole.rotation.y = a;
    scene.add(hole);
  }
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = 64;
  const pen = canvas.getContext("2d"), soft = pen.createRadialGradient(32, 32, 2, 32, 32, 32);
  soft.addColorStop(0, "rgba(255,255,255,1)"), soft.addColorStop(0.4, "rgba(255,255,255,.45)"), soft.addColorStop(1, "rgba(255,255,255,0)");
  pen.fillStyle = soft;
  pen.fillRect(0, 0, 64, 64);
  const picture = new THREE.CanvasTexture(canvas);
  for (let i = 0; i < 46; i++) {
    const spark = i > 35;
    const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: picture, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true }));
    scene.add(s);
    flames.push({ s, spark, off: roll(), life: spark ? 1.2 + roll() : 0.55 + 0.4 * roll(), x: (roll() - 0.5) * 1.3, z: (roll() - 0.5) * 1.3 });
  }
  glow = new THREE.PointLight(0xff9a50, 48, 60, 1.15);
  glow.position.set(0, 4.7, 0);
  glow.castShadow = true;
  glow.shadow.mapSize.set(1024, 1024);
  glow.shadow.normalBias = 0.05;
  scene.add(glow);
  const moon = new THREE.DirectionalLight(0x8fa6cc, 0.45);
  moon.position.set(20, 30, -20);
  scene.add(moon);
} else {
  const sun = new THREE.DirectionalLight(indoors ? 0xdfe8f2 : 0xf2efe6, indoors ? 2.4 : 2);
  sun.position.set(indoors ? -14 : -20, indoors ? 13 : 30, indoors ? -12 : -26);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  Object.assign(sun.shadow.camera, { left: -45, right: 45, top: 40, bottom: -40, near: 0.5, far: 130 });
  sun.shadow.normalBias = 0.05;
  scene.add(sun);
  if (indoors) {
    const plaster = paint(0x9c927c), panel = paint(0x55604f);
    box(0, 8.5, 2.1, 44, 11, 1, plaster), box(0, 1.5, 2, 44, 3, 1.1, panel);
    box(13.5, 7, -9, 1, 14, 24, plaster), box(13.4, 1.5, -9, 1, 3, 24, panel);
    const wood = paint(0x8a6b48), inside = paint(0x4a3827), X = 1.9, D = 1.35, Y = 4.4, z = 0.86;
    box(-X, Y / 2, z, 0.14, Y, D, wood), box(X, Y / 2, z, 0.14, Y, D, wood), box(0, Y / 2, z + 0.6, X * 2, Y, 0.1, inside);
    for (const y of [0.25, 1.6, 2.9, Y]) box(0, y, z, X * 2 + (y === Y ? 0.4 : 0), 0.14, D + (y === Y ? 0.3 : 0), wood);
    const tins = [0x8c3a2e, 0xb9a878, 0x3d5a4a, 0x7c8288, 0xa06a34];
    for (let i = 0; i < 15; i++) {
      const y = [0.32, 1.67, 2.97][i % 3], h = 0.4 + 0.35 * roll();
      const tin = new THREE.Mesh(new THREE.CylinderGeometry(0.2, 0.2, h, 14), paint(tins[i % 5], 0.5));
      tin.position.set(-1.5 + 0.62 * Math.floor(i / 3) + 0.2 * roll(), y + h / 2, z + 0.25 * roll());
      tin.castShadow = true;
      scene.add(tin);
    }
    for (const side of [-1, 1]) {
      const hinge = new THREE.Group();
      hinge.position.set(side * X, 2.2, z - D / 2 - 0.05);
      const door = new THREE.Mesh(new THREE.BoxGeometry(X - 0.03, 4, 0.12), wood);
      door.position.x = (-side * X) / 2;
      door.castShadow = door.receiveShadow = true;
      hinge.add(door);
      scene.add(hinge);
      open.push([hinge, side]);
    }
    const lamp = new THREE.PointLight(0xffd9a0, 45, 40, 1.6);
    lamp.position.set(-3, 9.5, -7);
    scene.add(lamp);
  } else {
    const brick = rows(64, 28, [126, 78, 60], "#6a6258", 0.4, [12, 2]), grey = rows(128, 64, [138, 132, 120], "#8b857a", 0.12, [10, 2]);
    box(-20, 8, 15, 70, 16, 1, brick), box(-20, 1, 14.6, 70, 2, 0.9, grey), box(38, 7, 17, 40, 14, 1, grey);
    for (let x = -48; x < 14; x += 11) box(x, 8.4, 14.6, 4, 5.4, 0.4, paint(0x23292c, 0.25)), box(x, 5.4, 14.3, 4.8, 0.5, 0.9, paint(0x8a8478));
    box(-20, 0.25, 11.5, 130, 0.5, 6, grey);
    if (clash) {
      const wood = rows(512, 100, [112, 90, 64], "#2a2018", 0.3, [1, 1]), tarp = paint(0x4b5444, 0.95), tyre = paint(0x1c1c1c);
      box(-100, 8, 15.2, 90, 16, 1, grey), box(70, 8, 15.2, 30, 16, 1, brick);
      box(132, 9, -4, 30, 18, 90, grey), box(112, 6, 34, 24, 12, 20, brick), box(-165, 9, 0, 20, 18, 90, brick);
      for (const b of data.boxes.slice(1)) {
        const w = b.x1 - b.x0, d = b.z1 - b.z0, x = (b.x0 + b.x1) / 2, z = (b.z0 + b.z1) / 2;
        if (b.height > 9) box(x, b.height / 2, z, w, b.height, d, brick), box(x, b.height + 0.2, z, w + 0.6, 0.4, d + 0.6, grey);
        else if (b.height > 5) {
          // A lorry with a tarpaulin.
          box(x + 1.3, 4.3, z, w - 2.6, 4.4, d, tarp), box(x - w / 2 + 1.2, 3.2, z, 2.4, 3.8, d - 0.4, paint(0x5d6b58));
          for (const a of [-3.4, 2, 3.9]) for (const s of [-1, 1]) {
            const wheel = new THREE.Mesh(new THREE.CylinderGeometry(1.05, 1.05, 0.7, 20), tyre);
            wheel.rotation.x = Math.PI / 2, wheel.position.set(x + a, 1.05, z + s * (d / 2 - 0.4)), wheel.castShadow = true, scene.add(wheel);
          }
        } else {
          for (let k = 0; k < Math.round(w / 2.5); k++) box(b.x0 + 1.25 + k * 2.5, 0.9, z, 2.4, 1.8, d, wood), k % 2 === 0 && box(b.x0 + 1.25 + k * 2.5, 2.7, z, 2.4, 1.8, d, wood);
          box(x, b.height / 2, z, w - 0.3, b.height - 0.1, d - 0.3, wood);
        }
      }
    }
    if (habits) {
      box(-6, 9, -112, 150, 18, 1, brick), box(-6, 1, -111.4, 150, 2, 0.9, grey), box(-58, 7, -50, 1, 14, 90, grey), box(54, 7, -50, 1, 14, 90, brick);
      for (let x = -75; x < 66; x += 11) box(x, 9.4, -111.3, 4, 5.4, 0.4, paint(0x23292c, 0.25)), box(x, 6.4, -111, 4.8, 0.5, 0.9, paint(0x8a8478));
      const low = rows(64, 28, [126, 78, 60], "#6a6258", 0.4, [1.6, 1.2]);
      for (const b of data.boxes.filter((b) => b.x1 - b.x0 < 150)) box((b.x0 + b.x1) / 2, b.height / 2, (b.z0 + b.z1) / 2, b.x1 - b.x0, b.height, b.z1 - b.z0, low), box((b.x0 + b.x1) / 2, b.height + 0.2, (b.z0 + b.z1) / 2, b.x1 - b.x0 + 0.6, 0.4, b.z1 - b.z0 + 0.6, grey);
    } else for (const x of [-34, 10]) box(x, 9, 9.4, 0.4, 18, 0.4, paint(0x39403c));
  }
}

const soft = (() => {
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = 64;
  const pen = canvas.getContext("2d"), round = pen.createRadialGradient(32, 32, 1, 32, 32, 32);
  round.addColorStop(0, "rgba(255,255,255,1)"), round.addColorStop(0.25, "rgba(255,255,255,.4)"), round.addColorStop(1, "rgba(255,255,255,0)");
  pen.fillStyle = round;
  pen.fillRect(0, 0, 64, 64);
  return new THREE.CanvasTexture(canvas);
})();
const halo = (color) => {
  const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: soft, color, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true }));
  scene.add(s);
  return s;
};
// The lamp on a hat: a beam, and a glow that is brighter the more it points here.
function hatLamp(index) {
  const beam = new THREE.SpotLight(0xffe2b0, 420, 95, 0.5, 0.65, 1.35), glow = halo(0xffe0a8);
  beam.castShadow = index === 0 || index === 3;
  beam.shadow.mapSize.set(1024, 1024);
  beam.shadow.normalBias = 0.06;
  scene.add(beam, beam.target);
  return (f) => {
    const head = matrix(f.body.Head), way = new THREE.Vector3(0, -0.13, -1).transformDirection(head);
    const at = new THREE.Vector3(0, 0.72, -1.05).applyMatrix4(head);
    beam.visible = glow.visible = f.lamp;
    beam.position.copy(at), beam.target.position.copy(at).addScaledVector(way, 20);
    const here = camera.position.clone().sub(at).normalize().dot(way);
    glow.position.copy(at);
    glow.scale.setScalar(0.4 + 0.9 * Math.max(0, here) ** 3);
  };
}
function flashLight() {
  const light = new THREE.PointLight(0xffb060, 0, 40, 1.6), glow = halo(0xffa850);
  scene.add(light);
  return (f) => {
    const at = new THREE.Vector3(0, 0.1, -3.6).applyMatrix4(matrix(f.gun));
    light.position.copy(at), glow.position.copy(at);
    light.intensity = f.flash ? (clash ? 12 : 100) : 0;
    glow.visible = f.flash;
    glow.scale.setScalar(clash ? 1.5 : 2.6);
  };
}

// The light on a gun.
function gunLamp() {
  const beam = new THREE.SpotLight(0xf0f4ff, 900, 110, 0.4, 0.6, 1.35), glow = halo(0xe6eeff);
  beam.castShadow = true, beam.shadow.mapSize.set(1024, 1024), beam.shadow.normalBias = 0.06;
  scene.add(beam, beam.target);
  return (f) => {
    const gun = matrix(f.gun), at = new THREE.Vector3(0, 0, -2.6).applyMatrix4(gun), way = new THREE.Vector3(...f.look);
    beam.intensity = f.light ? (beds ? 260 : 900) : 0;
    glow.visible = !!f.light;
    beam.position.copy(at), beam.target.position.copy(at).addScaledVector(way, 20);
    glow.position.copy(at);
    glow.scale.setScalar(0.4 + 1.2 * Math.max(0, camera.position.clone().sub(at).normalize().dot(way)) ** 3);
  };
}
// Somebody out in the dark, of whom only the gun flash shows.
const stranger = camp && (() => {
  const light = new THREE.PointLight(0xffb060, 0, 60, 1.4), glow = halo(0xffa850);
  light.position.set(-20, 4.4, -58), glow.position.copy(light.position), glow.scale.setScalar(4);
  scene.add(light);
  return (now) => {
    const on = data.foe.some((t) => now >= t && now < t + 0.05);
    light.intensity = on ? 260 : 0, glow.visible = on;
  };
})();

async function soldier(person) {
  const cloth = paint(0x4d5340, 0.95), body = {};
  for (const [name, size] of Object.entries(data.body)) {
    const ob = new THREE.Mesh(new THREE.BoxGeometry(...size), cloth);
    ob.matrixAutoUpdate = false;
    ob.visible = name !== "Head";
    ob.castShadow = ob.receiveShadow = true;
    scene.add(ob);
    body[name] = ob;
  }
  const worn = [];
  for (const placed of Object.values(person.worn)) {
    const mesh = models.worn[placed.item]?.find((m) => m.name === placed.name);
    if (!mesh) { console.error("no mesh", placed.item, placed.name); continue; }
    const ob = Object.values(await build(scene, [mesh]))[0];
    ob.geometry.computeBoundingBox();
    const middle = ob.geometry.boundingBox.getCenter(new THREE.Vector3());
    const size = ob.geometry.boundingBox.getSize(new THREE.Vector3());
    const stretch = new THREE.Vector3(...placed.size.map((n, i) => n / Math.max(size.getComponent(i), 1e-6)));
    worn.push({ ob, own: matrix(placed.cframe).scale(stretch).multiply(new THREE.Matrix4().makeTranslation(middle.negate())), body: placed.body });
  }
  const gun = await build(scene, models.guns[person.gun]);
  const bigger = new THREE.Matrix4().makeScale(...Array(3).fill(data.scale));
  const pivot = new THREE.Matrix4().makeTranslation(...person.pivot).invert();
  const lamp = yard && hatLamp(data.people.indexOf(person));
  const held = (camp || data.scene === "toss" || (yard && data.people.indexOf(person) === 0)) && (await build(scene, models.items.held));
  const fire = (yard || camp || clash) && flashLight();
  const torch = (camp || beds) && gunLamp();
  return (i) => {
    const f = person.frames[i];
    if (lamp) lamp(f);
    if (fire) fire(f);
    if (torch) torch(f);
    for (const ob of Object.values(held || {})) ob.visible = !!f.item, f.item && ob.matrix.copy(matrix(f.item));
    const stowed = !!f.item;
    for (const [name, ob] of Object.entries(body)) ob.matrix.copy(matrix(f.body[name]));
    for (const w of worn) w.ob.matrix.copy(matrix(f.body[w.body])).multiply(w.own);
    const base = matrix(f.gun);
    for (const [name, ob] of Object.entries(gun)) {
      if (name === "Magazine") ob.matrix.copy(matrix(f.magazine)).multiply(pivot);
      else ob.matrix.copy(f.parts[name] ? base.clone().multiply(matrix(f.parts[name])) : base);
      ob.matrix.multiply(bigger);
      if (yard) ob.visible = !stowed;
    }
  };
}

// Grenades in the air and on the ground, and what is left of them.
const thrown = data.bombs?.some?.((b) => b.length) && (await (async () => {
  const ob = new THREE.Group();
  for (const part of Object.values(await build(scene, models.items.held))) ob.add(part);
  scene.add(ob);
  const puffs = [];
  for (let k = 0; k < 70; k++) {
    const grey = 0.16 + 0.2 * roll(), s = new THREE.Sprite(new THREE.SpriteMaterial({ map: soft, color: new THREE.Color(grey * 1.1, grey, grey * 0.88), depthWrite: false, transparent: true }));
    scene.add(s);
    const a = roll() * 6.28, up = roll() ** 1.6;
    puffs.push({ s, way: new THREE.Vector3(Math.cos(a) * (1 - up * 0.6), up * 1.5, Math.sin(a) * (1 - up * 0.6)), far: 1.5 + 6.5 * roll(), big: 2.5 + 3.5 * roll() });
  }
  const bits = [];
  for (let k = 0; k < 60; k++) {
    const b = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.07, 0.13), paint(0x3a352c));
    const a = roll() * 6.28, v = 14 + 26 * roll();
    bits.push({ b, way: new THREE.Vector3(Math.cos(a) * v, 12 + 24 * roll(), Math.sin(a) * v), turn: roll() * 20 }), scene.add(b);
  }
  const light = new THREE.PointLight(0xffb870, 0, 90, 1.3), flash = halo(0xffc070);
  scene.add(light);
  return (i, now) => {
    const at = (data.bombs[i] || [])[0], before = (data.bombs[i - 1] || [])[0];
    ob.visible = !!at;
    if (at) {
      ob.position.set(at[0], Math.max(0.2, at[1]), at[2]);
      const gone = before ? Math.hypot(at[0] - before[0], at[2] - before[2]) : 0;
      let way = 0;
      for (let k = 1; k <= i; k++) { const a = (data.bombs[k] || [])[0], b = (data.bombs[k - 1] || [])[0]; if (a && b) way += Math.hypot(a[0] - b[0], a[2] - b[2]); }
      ob.rotation.set(way * 1.1, 0.6, gone > 0.01 ? 0.5 : Math.PI / 2);
    }
    const bang = data.bangs.find((b) => now >= b[0]), t = bang ? now - bang[0] : -1;
    light.intensity = t >= 0 && t < 0.1 ? 2600 * (1 - t * 9) : 0, flash.visible = t >= 0 && t < 0.07;
    if (bang) light.position.set(bang[1][0], 2, bang[1][2]), flash.position.copy(light.position), flash.scale.setScalar(13);
    for (const p of puffs) {
      p.s.visible = t >= 0;
      if (t < 0) continue;
      const go = 1 - Math.exp(-t * 7);
      p.s.position.set(bang[1][0], 0.5, bang[1][2]).addScaledVector(p.way, p.far * go + t * 0.8);
      p.s.position.x += t * 0.9;
      p.s.scale.setScalar(p.big * (0.35 + 0.65 * go) + t * 0.9);
      p.s.material.opacity = 0.95 * Math.exp(-t * 0.8) * Math.min(1, t * 30 + 0.3);
    }
    for (const { b, way, turn } of bits) {
      const y = 0.2 + way.y * t - 30 * t * t;
      b.visible = t >= 0 && y > 0;
      b.position.set(bang ? bang[1][0] + way.x * t : 0, y, bang ? bang[1][2] + way.z * t : 0), b.rotation.set(turn * t, turn * t * 0.7, 0);
    }
  };
})());

const people = [];
for (const person of data.people) people.push(await soldier(person));
window.count = data.people[0].frames.length;
window.draw = (i, small) => {
  const now = i / data.fps;
  for (const draw of people) draw(i);
  if (stranger) stranger(now);
  if (thrown) thrown(i, now);
  for (const f of flames) {
    const t = (now / f.life + f.off) % 1;
    f.s.position.set(f.x * (1 - 0.6 * t) + (f.spark ? Math.sin(now * 3 + f.off * 9) * 0.4 * t : 0), 2.7 + t * (f.spark ? 5 : 2.1), f.z * (1 - 0.6 * t));
    f.s.scale.setScalar(f.spark ? 0.09 : 1.5 * (1 - 0.65 * t));
    f.s.material.color.setRGB(1, 0.62 - 0.35 * t, 0.22 - 0.18 * t).multiplyScalar(f.spark ? 1.4 : 0.62);
    f.s.material.opacity = Math.min(1, t * 8) * (1 - t);
  }
  if (glow) glow.intensity = 46 * (1 + 0.1 * Math.sin(now * 11) + 0.08 * Math.sin(now * 23.7) + 0.06 * Math.sin(now * 5.1));
  for (const [hinge, side] of open) hinge.rotation.y = side * 1.85 * data.doors[i];
  if (hung) hung.rotation.x = data.swings[i];
  const shot = [...data.shots].reverse().find((s) => now >= s.from) || data.shots[0];
  const share = Math.min(1, (now - shot.from) / (shot.time || 10));
  const between = (a, b) => a.map((n, k) => n + ((b || a)[k] - n) * share);
  camera.fov = shot.fov || 30;
  camera.updateProjectionMatrix();
  if (shot.follow !== undefined) {
    // Beside one of them, a little slower than they are.
    const head = (k) => data.people[shot.follow].frames[Math.max(0, Math.min(window.count - 1, k))].body.Head;
    const middle = [0, 1, 2].map((k) => [-20, -10, 0, 10, 20].reduce((sum, d) => sum + head(i + d)[k] / 5, 0));
    const off = between(shot.at, shot.to);
    camera.position.set(...middle.map((n, k) => n + off[k]));
    camera.lookAt(middle[0], middle[1] - 1, middle[2]);
  } else {
    camera.position.set(...between(shot.at, shot.to));
    camera.lookAt(...between(shot.look, shot.then));
  }
  renderer.render(scene, camera);
  return renderer.domElement.toDataURL("image/jpeg", small ? 0.85 : 0.93);
};
window.ready = true;
