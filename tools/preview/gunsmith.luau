--!strict
-- Draws the gun building screen without Studio, from the layout the game uses:
--
--     lune run tools/preview/gunsmith <folder> [width] [height] [folder with icons]
--
-- The last word is the state, 1 to 4 (see below). Writes screen.html, which shows gun.png behind it and <part id>.png on the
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

local Builds = harness.shared("Gunsmith/Builds")
local PartShop = harness.shared("Traders/PartShop")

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

-- More guns to pick from: one bare, one with parts, and some from the shop.
local stash = Inventory.new("@stash", uid())
stash.grids = { { { x = 0, y = 0, turned = false, item = Inventory.new("marks", uid()) } } } :: any
stash.grids[1][1].item.count = 60000
local guns: { any } = { { item = gun, worn = true } }
for i, id in { "k45p_thorn", "vk47_bastion", "vd54", "pdw57_gale", "mp9_cicada", "m590_warden", "l115" } do
	if Items.get(id) and Gunsmith.moddable(id) then
		local other = Inventory.new(id, uid())
		Gunsmith.factory(other, uid)
		table.insert(guns, { item = other, worn = i == 1 })
	end
end
if #guns < 7 then
	for _, def in Items.list do
		if #guns < 7 and def.gun and Gunsmith.moddable(def.id) and #def.id % 3 == 0 then
			local other = Inventory.new(def.id, uid())
			Gunsmith.factory(other, uid)
			table.insert(guns, { item = other, worn = false })
		end
	end
end

-- 1 the gun alone, 2 the mouse on a point, 3 on one of your parts, 4 the parts for a place.
local state = process.args[5] or "4"
local optic = { holder = gun.uid, slot = "optic" }
local loose, fits = GunsmithLayout.loose(gun, owned)
assert(Inventory.add(stash, Inventory.new("optic_4x_tube", uid())) == nil)
local shop = PartShop.list(stash, {}, nil, 0)
local saved: { any } = {}
-- Saved builds: as it is now, plain, one with a scope, one for close up.
for i, changes in
	{
		{},
		{ optic = "", muzzle = "fh_cage", stock = "stock_sentry_std" },
		{ optic = "optic_4x_tube" },
		{ optic = "optic_dot_micro", muzzle = "comp_556", left = "tac_combo" },
	} :: { { [string]: string } }
do
	local other = Inventory.copy(gun)
	for slot, id in changes do
		for _, spot in Gunsmith.spots(other) do
			if spot.slot.name == slot then
				Gunsmith.swap(
					other,
					spot.holder.uid,
					slot,
					if id ~= "" then Inventory.new(id, uid()) else nil
				)
			end
		end
	end
	local build = Builds.of(other)
	table.insert(saved, {
		index = i,
		item = Builds.make(build, mag),
		plan = Builds.plan(gun, stash, build, shop),
	})
end
local out = GunsmithLayout.solve({
	width = width,
	height = height,
	gun = gun,
	guns = guns,
	owned = if state == "4" then { optic_4x_tube = 1, optic_holo_box = 1 } else owned,
	place = if state == "4" then optic else nil,
	hover = if state == "4"
		then { part = "optic_4x_tube", holder = gun.uid, slot = "optic", count = 1 }
		elseif state == "3" then loose[2]
		else nil,
	over = if state == "2" then { holder = gun.uid, slot = "muzzle" } else nil,
	loose = loose,
	fits = fits,
	all = true,
	shop = shop,
	saved = saved,
	builds = state == "5",
	sureBuild = nil,
	sure = if state == "4" then "mount_riser_q" else nil,
	scroll = 0,
	money = 60000,
	keys = true,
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
