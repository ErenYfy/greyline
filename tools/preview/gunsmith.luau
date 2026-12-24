--!strict
-- Draws the gun building screen without Studio, from the layout the game uses:
--
--     lune run tools/preview/gunsmith <folder> [width] [height]
--
-- Writes screen.html, which shows gun.png behind it and <part id>.png on the
-- tiles, and scene.json for tools/preview/gunsmith.py, which makes those.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../../tests/harness")
local Gunsmith = harness.shared("Gunsmith")
local GunsmithLayout = harness.shared("Menu/GunsmithLayout")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")

local folder = process.args[1]
local width, height = tonumber(process.args[2]) or 1920, tonumber(process.args[3]) or 1080

local count = 0
local function uid(): string
	count += 1
	return `p{count}`
end

local gun = Inventory.new("ar556_sentry", uid())
Gunsmith.factory(gun, uid)
local mag = Inventory.new("mag_ar556_30", uid())
mag.rounds = table.create(30, "ammo_556_fmj")
gun.parts.magazine = mag
local function put(holder: any, slot: string, id: string)
	local _, problem = Gunsmith.swap(gun, holder.uid, slot, Inventory.new(id, uid()))
	assert(problem == nil, `{id}: {problem}`)
end
put(gun, "muzzle", "supp_556")
put(gun, "stock", "stock_sentry_mod")
put(gun, "optic", "optic_holo_mini")
put(gun.parts.handguard, "bottom", "grip_vert_tread")

local owned: { [string]: number } = {}
for _, id in
	{
		"optic_dot_tube",
		"optic_4x_tube",
		"optic_dot_micro",
		"mount_cantilever",
		"optic_6x_vault",
		"optic_holo_box",
	}
do
	assert(Items.get(id), id)
	owned[id] = if id == "optic_dot_micro" then 2 else 1
end

local out = GunsmithLayout.solve({
	width = width,
	height = height,
	gun = gun,
	owned = owned,
	place = { holder = gun.uid, slot = "optic" },
	hover = "optic_4x_tube",
	all = true,
	scroll = 0,
	guns = 3,
	index = 1,
	look = { yaw = 14, pitch = -6, near = 1 },
})

local function css(c: any, fade: number?): string
	return `rgba({c[1]},{c[2]},{c[3]},{1 - (fade or 0)})`
end
local ALIGN = { left = "left", right = "right", middle = "center" }
local boxes, pictures = {}, {}
for _, e in out.sheet do
	local style = `left:{e.x}px;top:{e.y}px;width:{e.w}px;height:{e.h}px;`
	style ..= `line-height:{e.h}px;text-align:{ALIGN[e.align or "left"]};`
	if e.fill then
		style ..= `background:{css(e.fill, e.fade)};`
	end
	if e.line then
		style ..= `box-shadow:0 0 0 1px {css(e.line)};`
	end
	if e.round then
		style ..= `border-radius:{e.round}px;`
	end
	if e.turn then
		style ..= `transform:rotate({e.turn}deg);`
	end
	if e.picture then
		pictures[e.picture] = true
		style ..= `background:url({e.picture}.png) center/contain no-repeat;opacity:{1 - (e.fade or 0)};`
	end
	if e.text then
		style ..= `color:{css(e.colour)};font-size:{e.size * 0.88}px;font-weight:{if e.bold then 700 else 500};`
	end
	table.insert(boxes, `<p style="{style}">{e.text or ""}</p>`)
end
fs.writeFile(
	`{folder}/screen.html`,
	`<!doctype html><meta charset=utf-8><style>body\{margin:0;width:{width}px;height:{height}px;overflow:hidden;background:url(gun.png) 0 0/{width}px {height}px,radial-gradient(circle at 42% 38%,#34383a,#141616 75%)}p\{position:absolute;margin:0;font-family:Montserrat,Arial,sans-serif;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}</style>{table.concat(
		boxes
	)}`
)

local function numbers(frame: any): { number }
	return { frame:GetComponents() }
end
local layout = Gunsmith.layout(gun)
local own, parts, wanted = {}, {}, {}
for mesh, frame in layout.own do
	own[mesh] = if frame then numbers(frame) else false
end
for _, part in layout.parts do
	table.insert(parts, { id = part.id, kind = part.kind, frame = numbers(part.frame) })
end
for id in pictures do
	table.insert(wanted, id)
end
fs.writeFile(
	`{folder}/scene.json`,
	serde.encode("json", {
		gun = gun.id,
		own = own,
		parts = parts,
		pictures = wanted,
		camera = numbers(out.camera),
		field = out.field,
		width = width,
		height = height,
	})
)
