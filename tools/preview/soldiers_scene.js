// The scene soldiers.py films: soldiers on a marked floor that goes by as they walk.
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
renderer.toneMappingExposure = 1.1;
document.body.append(renderer.domElement);
const camera = new THREE.PerspectiveCamera(24, W / data.films.length / H, 0.1, 500);
const lying = new THREE.Matrix4();

function marked() {
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = 256;
  const pen = canvas.getContext("2d");
  pen.fillStyle = "#77715f";
  pen.fillRect(0, 0, 256, 256);
  pen.fillStyle = "#6a6454";
  pen.fillRect(0, 0, 128, 128), pen.fillRect(128, 128, 128, 128);
  const picture = new THREE.CanvasTexture(canvas);
  picture.wrapS = picture.wrapT = THREE.RepeatWrapping;
  picture.repeat.set(50, 50); // 200 studs, so a square is 2
  picture.anisotropy = 8;
  picture.colorSpace = THREE.SRGBColorSpace;
  return picture;
}

async function soldier(film) {
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0xa9b8c8);
  scene.fog = new THREE.Fog(0xa9b8c8, 40, 110);
  scene.environment = environment;
  scene.environmentIntensity = 0.55;
  const sun = new THREE.DirectionalLight(0xfff2df, 3);
  sun.position.set(-5, 9, -6);
  sun.castShadow = true;
  sun.shadow.mapSize.set(1024, 1024);
  Object.assign(sun.shadow.camera, { left: -6, right: 6, top: 6, bottom: -6, near: 0.5, far: 30 });
  sun.shadow.normalBias = 0.02;
  scene.add(sun, sun.target);
  const floor = new THREE.Mesh(new THREE.PlaneGeometry(200, 200), new THREE.MeshStandardMaterial({ map: marked(), roughness: 1 }));
  floor.rotation.x = -Math.PI / 2;
  floor.position.y = -3;
  floor.receiveShadow = true;
  scene.add(floor);
  const cloth = new THREE.MeshStandardMaterial({ color: 0x4d5340, roughness: 0.95 });
  const skin = new THREE.MeshStandardMaterial({ color: 0xc9a082, roughness: 0.8 });
  const boot = new THREE.MeshStandardMaterial({ color: 0x3a342b, roughness: 0.9 });
  const glove = new THREE.MeshStandardMaterial({ color: 0x2f3029, roughness: 0.9 });
  const looks = { Head: skin, LeftFoot: boot, RightFoot: boot, LeftHand: glove, RightHand: glove };
  const wall = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshStandardMaterial({ color: 0x8d8578, roughness: 1 }));
  wall.castShadow = wall.receiveShadow = true;
  scene.add(wall);
  const body = {};
  for (const [name, size] of Object.entries(data.body)) {
    const ob = new THREE.Mesh(new THREE.BoxGeometry(...size), looks[name] || cloth);
    ob.castShadow = ob.receiveShadow = true;
    ob.matrixAutoUpdate = false;
    scene.add(ob);
    if (name === "Head" && Object.values(film.worn).some((w) => w.item.startsWith("head_"))) ob.visible = false;
    body[name] = ob;
  }
  const worn = [];
  for (const placed of Object.values(film.worn)) {
    const mesh = models.worn[placed.item]?.find((m) => m.name === placed.name);
    if (!mesh) { console.error("no mesh", placed.item, placed.name); continue; }
    const ob = Object.values(await build(scene, [mesh]))[0];
    ob.geometry.computeBoundingBox();
    const middle = ob.geometry.boundingBox.getCenter(new THREE.Vector3());
    const size = ob.geometry.boundingBox.getSize(new THREE.Vector3());
    const stretch = new THREE.Vector3(...placed.size.map((n, i) => n / Math.max(size.getComponent(i), 1e-6)));
    const own = matrix(placed.cframe).scale(stretch).multiply(new THREE.Matrix4().makeTranslation(middle.negate()));
    worn.push({ ob, own, body: placed.body });
  }
  const gun = film.gun ? await build(scene, models.guns[film.gun]) : {};
  const hung = [];
  for (const spare of Object.values(film.hung || {})) hung.push([spare, Object.values(await build(scene, models.guns[spare.gun]))]);
  const loaded = []; // a magazine that takes the place of the gun's own
  for (const part of Object.values(film.fitted || {}))
    for (const [name, ob] of Object.entries(await build(scene, models.items[part.id])))
      if (part.without?.[name]) ob.visible = false;
      else loaded.push([ob, matrix(part.at), part.id.startsWith("mag_")]);
  const off = Object.values(film.off || {}), swapped = loaded.some((part) => part[2]);
  const items = {};
  for (const id of new Set(film.frames.map((f) => f.item?.id).filter(Boolean))) items[id] = await build(scene, models.items[id]);
  const flash = new THREE.Mesh(new THREE.IcosahedronGeometry(0.2, 1), new THREE.MeshBasicMaterial({ color: 0xffd890 }));
  scene.add(flash);
  const bigger = new THREE.Matrix4().makeScale(...Array(3).fill(film.scale || 1)); // Guns/Size
  const pivot = film.gun ? new THREE.Matrix4().makeTranslation(...film.pivot).invert() : null;
  const props = (film.props || []).map((p) => {
    const ob = new THREE.Mesh(new THREE.BoxGeometry(...p.size), new THREE.MeshStandardMaterial({ color: p.colour || 0x8d8578, roughness: 0.95 }));
    ob.castShadow = ob.receiveShadow = true;
    scene.add(ob);
    // `frame`: where it stands seen from the body's middle, turned as well.
    if (p.frame) ob.applyMatrix4(matrix(p.frame));
    return [ob, p.at];
  });
  return (n) => {
    const views = data.views?.length ? data.views : [null], view = views[n % views.length], i = Math.floor(n / views.length);
    const f = film.frames[Math.min(i, film.frames.length - 1)];
    for (const [name, ob] of Object.entries(body)) ob.matrix.copy(matrix(f.body[name]));
    for (const w of worn) w.ob.matrix.copy(matrix(f.body[w.body])).multiply(w.own);
    for (const [spare, set] of hung)
      for (const ob of set) ob.matrix.copy(matrix(f.body[spare.body])).multiply(matrix(spare.at)).multiply(bigger);
    const base = f.gun && matrix(f.gun);
    for (const [name, ob] of Object.entries(gun)) {
      ob.visible = !!f.gun && (name !== "Magazine" || (!!f.magazine && !swapped)) && !off.includes(name);
      if (!ob.visible) continue;
      if (name === "Magazine") ob.matrix.copy(matrix(f.magazine)).multiply(pivot);
      else ob.matrix.copy(f.parts[name] ? base.clone().multiply(matrix(f.parts[name])) : base);
      ob.matrix.multiply(bigger);
    }
    for (const [ob, at, moves] of loaded)
      if ((ob.visible = !!f.gun && (!moves || !!f.magazine)))
        ob.matrix.copy(moves ? matrix(f.magazine).multiply(pivot) : base).multiply(bigger).multiply(at);
    for (const [id, set] of Object.entries(items))
      for (const ob of Object.values(set)) (ob.visible = f.item?.id === id) && ob.matrix.copy(matrix(f.item.at));
    flash.visible = f.flash && !!f.gun;
    if (flash.visible) flash.position.set(...film.muzzle).applyMatrix4(base);
    // The floor goes by; the sun and the camera stay with the soldier.
    floor.material.map.offset.set((f.ground[0] / 4) % 1, (-f.ground[1] / 4) % 1);
    floor.position.y = -3 - f.height;
    wall.visible = !!f.wall;
    if (f.wall) {
      const [ahead, thick, high] = f.wall;
      wall.scale.set(4, high, thick);
      wall.position.set(0, floor.position.y + high / 2, -ahead - thick / 2);
    }
    const turn = ((film.view ?? 215) * Math.PI) / 180, lift = 0.22;
    const middle = new THREE.Vector3(0, -0.55 - f.height * 0.6, 0);
    camera.position.set(Math.sin(turn) * Math.cos(lift), Math.sin(lift), Math.cos(turn) * Math.cos(lift)).multiplyScalar(17).add(middle);
    camera.lookAt(middle);
    if (view) {
      // From the eyes of somebody who stands that far away.
      const way = ((view[0] + 180) * Math.PI) / 180;
      camera.position.set(Math.sin(way) * view[1], 1.5 - f.height, Math.cos(way) * view[1]);
      camera.lookAt(0, -0.6, 0);
    }
    camera.fov = view ? view[2] : 24;
    camera.updateProjectionMatrix();
    for (const [ob, at] of props) if (at) ob.position.set(at[0] - f.ground[0], at[1] - 3, at[2] - f.ground[1]);
    if (film.fixed) {
      // A camera that stands still while they go by.
      const [at, to] = film.fixed;
      camera.position.set(at[0] - f.ground[0], at[1] - 3, at[2] - f.ground[1]);
      camera.lookAt(to[0] - f.ground[0], to[1] - 3, to[2] - f.ground[1]);
    }
    return [scene, f.name];
  };
}

const environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
const soldiers = [];
for (const film of data.films) soldiers.push(await soldier(film));
window.count = Math.max(...data.films.map((f) => f.frames.length)) * (data.views?.length || 1);
window.draw = (i, small) => {
  const names = [], wide = W / soldiers.length;
  renderer.setScissorTest(true);
  soldiers.forEach((draw, n) => {
    const [scene, name] = draw(i);
    names.push(name);
    renderer.setViewport(n * wide, 0, wide, H);
    renderer.setScissor(n * wide, 0, wide, H);
    renderer.render(scene, camera);
  });
  if (!small) return renderer.domElement.toDataURL("image/jpeg", 0.92);
  const sheet = document.createElement("canvas");
  (sheet.width = W), (sheet.height = H);
  const pen = sheet.getContext("2d");
  pen.drawImage(renderer.domElement, 0, 0);
  pen.font = "15px sans-serif";
  pen.fillStyle = "#000";
  names.forEach((name, n) => pen.fillText(`${name} ${i}`, n * wide + 6, 18));
  return sheet.toDataURL("image/jpeg", 0.9);
};
window.ready = true;
