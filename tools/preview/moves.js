// Draws the frames of moves.py and soldiers.py.
// Usage: node moves.js <folder> <width>x<height> <every> [scene file]
const fs = require("fs");
const http = require("http");
const path = require("path");
const { chromium } = require("playwright");

const [folder, size, every, scene] = process.argv.slice(2);
const [width, height] = size.split("x").map(Number);
const three = process.env.THREE || process.cwd();
const page_ = `<!doctype html><body style="margin:0;background:#000"><script type="importmap">
{"imports":{"three":"/three/build/three.module.js","three/addons/":"/three/examples/jsm/"}}</script>
<script type="module" src="/scene.js"></script>`;
const types = { ".js": "text/javascript", ".json": "application/json", ".png": "image/png" };

const server = http.createServer((ask, answer) => {
  const url = decodeURIComponent(ask.url.split("?")[0]);
  if (url === "/") return answer.setHeader("content-type", "text/html"), answer.end(page_);
  const own = { "/scene.js": scene || "moves_scene.js", "/stage.js": "stage.js" }[url];
  const file = url.startsWith("/three/")
    ? path.join(three, "node_modules", url)
    : own ? path.join(__dirname, own) : path.join(folder, url);
  answer.setHeader("content-type", types[path.extname(file)] || "application/octet-stream");
  fs.createReadStream(file).on("error", () => (answer.statusCode = 404, answer.end())).pipe(answer);
});

server.listen(0, async () => {
  const browser = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
  const page = await browser.newPage({ viewport: { width, height } });
  page.on("console", (line) => line.type() === "error" && console.log(line.text()));
  page.on("pageerror", (problem) => console.log(String(problem)));
  await page.goto(`http://localhost:${server.address().port}/?w=${width}&h=${height}`);
  await page.waitForFunction("window.ready", null, { timeout: 90000 });
  const count = await page.evaluate("window.count");
  const step = Number(every) || 1;
  if (!process.env.PART) for (const old of fs.readdirSync(folder)) if (/^\d+\.jpg$/.test(old)) fs.unlinkSync(path.join(folder, old));
  const [part, parts] = (process.env.PART || "1/1").split("/").map(Number), each = Math.ceil(count / step / parts);
  for (let n = each * (part - 1), i = n * step; i < count && n < each * part; i += step, n++) {
    const url = await page.evaluate(`window.draw(${i}, ${step > 1})`);
    fs.writeFileSync(path.join(folder, String(n).padStart(5, "0") + ".jpg"), Buffer.from(url.split(",")[1], "base64"));
  }
  await browser.close();
  server.close();
});
