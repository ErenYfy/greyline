--!strict
-- Draws the gun building screen without Studio, from the layout the game uses:
--
--     lune run tools/preview/gunsmith <folder> [width] [height] [folder with icons]
--
-- Writes screen.html, which shows gun.png behind it and <part id>.png on the
-- tiles, and scene.json for tools/preview/gunsmith.py, which makes those.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local draw = require("./sheet")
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
		"sling_strap",
		"tac_laser",
		"tac_combo",
	}
do
	assert(Items.get(id), id)
	owned[id] = if id == "optic_dot_micro" then 2 else 1
end

-- 1 the gun alone, 2 the mouse on a point, 3 the free places, 4 the parts for one.
local state = process.args[5] or "4"
local out = GunsmithLayout.solve({
	width = width,
	height = height,
	gun = gun,
	owned = owned,
	place = if state == "4" then { holder = gun.uid, slot = "optic" } else nil,
	hover = if state == "4" then "optic_4x_tube" else nil,
	over = if state == "2" then { holder = gun.uid, slot = "muzzle" } else nil,
	adding = state == "3",
	fits = GunsmithLayout.fits(gun, owned),
	all = true,
	scroll = 0,
	money = 60000,
	guns = 3,
	index = 1,
	orders = {
		{
			name = "For a Bad Shoulder",
			task = {
				kind = "build",
				sort = "rifle",
				has = { "scope", "suppressor" },
				most = { recoil = 60, weight = 4.5 },
			},
		},
	},
	look = { yaw = 8, pitch = -5, near = 1 },
})

local pictures = {}
for _, e in out.sheet do
	if e.picture then
		pictures[e.picture] = true
	end
end
local BACK = `url(gun.png) 0 0/{width}px {height}px,radial-gradient(circle at 42% 38%,#3a3e40,#1a1c1d 75%)`
fs.writeFile(`{folder}/screen.html`, draw(out.sheet, width, height, BACK, process.args[4] or folder))

local function numbers(frame: any): { number }
	return { frame:GetComponents() }
end
local layout = Gunsmith.layout(gun)
local own, parts, wanted = {}, {}, {}
for mesh, frame in layout.own do
	own[mesh] = if frame then numbers(frame) else false
end
for _, part in layout.parts do
	local without = {}
	for mesh in part.without do
		table.insert(without, mesh)
	end
	table.insert(parts, {
		id = part.id,
		kind = part.kind,
		frame = numbers(part.frame),
		without = without,
		stretch = part.stretch,
	})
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
