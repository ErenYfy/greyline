--!strict
-- Draws the inventory screen without Studio, from the same layout and colours
-- the game uses:
--
--   lune run tools/preview/inventory <out.html> [raid|stash|cases|inspect|menu|split|why|health|hurt|map|sets] [folder with icons] [width] [height] [pan]
--
-- A small size shows it as on a phone, moved `pan` pixels to the left.
--
-- Icons are <item id>.png from icon.py. Open the file in any browser. The page
-- needs the fonts folder that sheet.luau speaks of.
local fs = require("@lune/fs")
local process = require("@lune/process")
local harness = require("../../tests/harness")
local Inventory = harness.shared("Inventory")
local Layout = harness.shared("Menu/InventoryLayout")
local InventorySheet = harness.shared("Menu/InventorySheet")
local Look = harness.shared("Menu/Look")
-- "#" is for the game: a key that can't be put elsewhere.
Look.named = function(text: string): string
	return (string.gsub(text, "%[#", "["))
end
local Choices = harness.shared("Menu/ChoiceLayout")
local Compare = harness.shared("Menu/Compare")
local Inspect = harness.shared("Menu/InspectLayout")
local Moves = harness.shared("Menu/InventoryMoves")
local Reasons = harness.shared("Menu/Reasons")
local Split = harness.shared("Menu/SplitLayout")
local Tip = harness.shared("Menu/TipLayout")
local Search = harness.shared("Inventory/Search")
local Uses = harness.shared("Items/Uses")
local Zoom = harness.shared("Menu/Zoom")
local draw = require("./sheet")

local made = 0
local function new(id: string, count: number?): any
	made += 1
	local item = Inventory.new(id, `p{made}`)
	item.count = count or item.count
	return item
end
local function mag(rounds: number): any
	local item = new("mag_ar556_30")
	item.rounds = table.create(rounds, "ammo_556_fmj")
	return item
end
local function gun(id: string, rounds: number): any
	local item = new(id)
	local fits: any = nil
	for _, def in harness.shared("Items").list do
		if def.magazine and table.find(def.magazine.fits, id) and def.magazine.size >= rounds then
			fits = if fits and fits.magazine.size <= def.magazine.size then fits else def
		end
	end
	local round = ""
	for _, def in harness.shared("Items").list do
		if def.ammo and fits and def.ammo.caliber == fits.magazine.caliber then
			round = if round == "" or string.find(def.id, "fmj") then def.id else round
		end
	end
	harness.shared("Gunsmith").factory(item, function()
		made += 1
		return `p{made}`
	end)
	if fits then
		local magazine = new(fits.id)
		magazine.rounds = table.create(rounds, round)
		item.parts = item.parts or {}
		item.parts.magazine, item.chamber = magazine, round
	end
	return item
end
-- One with these parts on it, "handguard/left" = "tac_light".
local function build(id: string, magazine: string?, parts: { { string } }): any
	local Gunsmith = harness.shared("Gunsmith")
	local item = harness.shared("Traders").make(id, function()
		made += 1
		return `p{made}`
	end)
	if magazine then
		item.parts.magazine = new(magazine)
		item.parts.magazine.rounds = table.create(30, "ammo_556_fmj")
	end
	for _, part in parts do
		local holder, way = item, string.split(part[1], "/")
		for i = 1, #way - 1 do
			holder = holder.parts[way[i]]
		end
		local _, problem = Gunsmith.swap(item, holder.uid, way[#way], new(part[2]))
		assert(problem == nil, `{part[2]}: {problem}`)
	end
	return item
end
local function found(item: any): any
	item.found = true
	return item
end
local function fill(holder: any, items: { any })
	for _, item in items do
		assert(Inventory.add(holder, item) == nil, item.id)
	end
end

local scene = process.args[2] or "raid"
local icons = process.args[3]
local me, others = new("@person"), {}
local opened: { any } = {}
me.parts = {
	primary = gun("ar556_sentry", 29),
	holster = gun("k45p_thorn", 7),
	rig = new("rig_grimwald_harrier"),
	backpack = new("pack_grimwald_trizip"),
	helmet = new("helmet_clearholt_warden"),
	headset = new("headset_strake_freeman"),
	armor = new("carrier_strake_op6"),
}
me.parts.secure, me.parts.special1 = new("secure_box_s"), new("surgery_kit")
fill(me.parts.secure, { new("key_dock_cage"), new("gold_chain") })
fill(me.parts.rig, { mag(30), mag(30), mag(17), new("grenade_frag"), new("grenade_smoke") })
fill(me, { new("bandage"), new("brass_lighter") })
fill(me.parts.backpack, {
	found(new("car_battery")),
	new("ammo_556_fmj", 60),
	found(new("chocolate_bar")),
	found(new("data_drive")),
	found(new("electric_motor")),
	found(new("coffee_can")),
})
local wounds = scene == "health" or scene == "hurt"
if wounds then
	-- What heals is on this page, half of it used.
	local kit, pills, splint = new("medkit_field"), new("painkillers"), new("splint_alu")
	kit.uses, pills.uses, splint.uses = 180, 3, 2
	fill(me, { new("tourniquet"), new("bandage") })
	fill(me.parts.backpack, { kit, pills, splint, new("water_bottle"), new("stew_can") })
end
local OVER = { inspect = true, menu = true, split = true, why = true }
if scene == "stash" or scene == "hurt" or scene == "sets" or OVER[scene] then
	local stash = new("@stash")
	fill(stash, {
		gun("vd54_steppe", 9),
		new("pack_grimwald_trizip"),
		gun("vk47_bastion", 29),
		mag(30),
		new("carrier_drift3"),
		new("field_radio"),
		new("daypack"),
		new("helmet_varrow_hc"),
		gun("pdw57_gale", 49),
		new("face_strake_m50"),
		new("rig_grimwald_t56"),
		new("fuel_canister"),
		new("electric_motor"),
		mag(30),
		mag(30),
		mag(12),
		new("ammo_556_fmj", 60),
		new("ammo_556_fmj", 60),
		new("ammo_556_fmj", 44),
		new("circuit_board"),
		new("gold_chain"),
		new("duct_tape"),
		new("duct_tape"),
		new("grenade_frag"),
		new("grenade_frag"),
		new("bandage"),
		new("bandage"),
		new("tourniquet"),
		new("chocolate_bar"),
		new("car_battery"),
		new("marks", 184500),
		new("crowns", 640),
		found(new("optic_4x_tube")),
		new("grip_vert_post"),
		found(new("supp_556")),
		new("stew_can"),
		found(new("water_bottle")),
		new("medkit_field"),
		found(new("lab_flask")),
		found(new("wrench_adjust")),
		new("case_ammo"),
	})
	others = { stash }
elseif scene == "guns" then
	-- The same gun bare, with a few parts, and with everything on it.
	local stash = new("@stash")
	local full = {
		{ "optic", "optic_lpvo_8" },
		{ "muzzle", "supp_556_long" },
		{ "stock", "stock_sentry_mod" },
		{ "handguard/bottom", "grip_vert_tread" },
		{ "handguard/right", "tac_light" },
		{ "pistolgrip", "pg_ar_ergo" },
	}
	fill(stash, {
		build("ar556_sentry", nil, {}),
		build(
			"ar556_sentry",
			"mag_ar556_30",
			{ { "optic", "optic_holo_mini" }, { "handguard/bottom", "grip_vert_tread" } }
		),
		build("ar556_sentry", "mag_ar_drum", full),
		build("vk47_bastion", nil, {}),
		gun("vk47_bastion", 29),
		build("vk47_bastion", "mag_vk47_30", { { "muzzle", "supp_762x39" } }),
		mag(30),
		mag(30),
		new("ammo_556_fmj", 60),
		new("ammo_556_fmj", 44),
		found(new("supp_556")),
		new("optic_holo_box"),
		new("daypack"),
		new("helmet_varrow_hc"),
		new("water_bottle"),
		new("bandage"),
		new("bandage"),
		new("duct_tape"),
		new("grenade_frag"),
		new("marks", 184500),
	})
	me.parts.primary = build("ar556_sentry", "mag_ar_drum", full)
	others = { stash }
elseif scene == "cases" or scene == "case-menu" or scene == "labels" then
	local stash, case = new("@stash"), new("case_ammo")
	fill(stash, {
		new("case_items"),
		new("case_weapons"),
		new("case_medical"),
		new("case_mags"),
		case,
		new("case_money"),
		new("case_grenades"),
		new("case_keys"),
		new("ammobox_9mm"),
		new("ammobox_556"),
		new("ammobox_12"),
	})
	fill(case, {
		new("ammobox_545"),
		new("ammobox_308"),
		new("ammobox_338"),
		new("ammo_556_ap", 60),
		new("ammo_556_ap", 60),
		new("ammo_9mm_hp", 50),
		new("ammo_12_slug", 12),
	})
	-- What their owner wrote on them, and what they keep.
	for id, word in { case_items = 8, case_ammo = 4, case_mags = 10, case_medical = 5 } do
		for _, placed in stash.grids[1] do
			placed.item.label = if placed.item.id == id then word else placed.item.label
			placed.item.locked = placed.item.id == "case_weapons" or placed.item.locked
		end
	end
	fill(
		stash,
		{ gun("vd54_steppe", 9), new("gold_chain"), new("old_watch"), new("data_drive"), new("daypack") }
	)
	for _, placed in stash.grids[1] do
		local id = placed.item.id
		placed.item.locked = if id == "vd54_steppe"
				or id == "old_watch"
				or id == "data_drive"
			then true
			else placed.item.locked
		placed.item.label = if id == "daypack" then 11 else placed.item.label
	end
	others, opened = { stash }, if scene == "cases" then { { root = stash, bag = case } } else {}
else
	local body, crate = new("@person"), new("@crate")
	body.parts = {
		primary = gun("vk47_bastion", 12),
		rig = new("rig_grimwald_t56"),
		helmet = new("helmet_varrow_hc"),
	}
	body.parts.tag = new("soldier_tag")
	body.parts.tag.tag = { name = "Somebody", level = 17 }
	fill(body, { found(new("ammo_556_fmj", 34)) })
	fill(crate, {
		found(mag(8)),
		found(new("gold_chain")),
		found(new("bandage")),
		found(new("fuel_canister")),
		found(new("optic_holo_box")),
		found(new("coffee_can")),
		found(new("ammobox_545")),
	})
	-- As somebody sees it who is at the rig and has the backpack still to do.
	local pack, pills = new("daypack"), new("painkillers")
	body.parts.backpack = pack
	fill(pack, { new("ration_can") })
	fill(body.parts.rig, { pills, new("bandage") })
	local seen: { [string]: boolean } = {}
	for _, item in { body.grids[1][1].item, pills, table.unpack(Search.plain(body)) } do
		seen[item.uid] = true
	end
	body = Search.view(body, seen, Search.finding(body, Search.next(body, seen), 1, 0))
	others = { body, crate }
end

local lobby = scene ~= "raid" and scene ~= "health" and scene ~= "map"
local screen, height = tonumber(process.args[4]) or 1920, tonumber(process.args[5]) or 1080
local pan = tonumber(process.args[6]) or 0
local scale = Zoom.scale(screen, height)
local least = if wounds then harness.shared("Menu/HealthSheet").LEAST else 1920
local width = math.max(screen, math.floor(least * scale + 0.5))
local layout = Layout.solve({
	width = width,
	height = height,
	lobby = lobby,
	scale = scale,
	person = me,
	health = wounds,
	map = scene == "map",
	others = others,
	opened = opened,
	scroll = {},
	needed = function(item)
		if not harness.shared("Features").quests then
			return false
		end
		return item.id == "car_battery" or item.id == "data_drive"
	end,
	wanted = function(item)
		return item.id == "electric_motor" or item.id == "coffee_can"
	end,
})

local weight = Inventory.weight(me)
local meters: { any } = {
	{ name = "Health", value = "412", share = 412 / 440, colour = Look.health },
	{ name = "Water", value = "84", share = 0.84, colour = Look.water },
	{ name = "Energy", value = "91", share = 0.91, colour = Look.energy },
	InventorySheet.armor(me),
	{
		name = "Weight",
		value = string.format("%.1f kg", weight),
		share = weight / 55,
		colour = Look.weight,
	},
}
if lobby then
	meters = { meters[1], meters[4], meters[5] }
end
local health: any = nil
if wounds then
	local Body = harness.shared("Health/Body")
	local body = Body.new()
	local parts = body.parts
	parts.thorax.hp, parts.thorax.light = 61, true
	parts.leftLeg.hp, parts.leftLeg.heavy, parts.leftLeg.broken = 19, true, true
	parts.rightArm.hp = 0
	parts.stomach.hp = 48
	parts.rightLeg.hp, parts.rightLeg.fresh = 57, 131
	body.relief, body.water, body.energy = 142, 46, 71
	health = {
		w = layout.columns.worn.w,
		h = layout.columns.worn.h,
		s = scale,
		now = 1000,
		money = 184500,
	}
	if lobby then
		meters[1].value, meters[1].share = "354", 354 / 450
		health.injuries = {
			speed = 1,
			state = {
				at = 700,
				parts = {
					leftLeg = { share = 0.3, broken = true },
					thorax = { share = 0.58 },
					rightArm = { share = 0.44 },
				},
			},
		}
	else
		health.body, health.best = body, "Tourniquet, left leg"
		local hp, most = Body.total(body)
		meters[1].value, meters[1].share = tostring(hp), hp / most
		meters[2].value, meters[2].share = "46", 0.46
		meters[3].value, meters[3].share = "71", 0.71
	end
end
local night = tonumber(process.args[7]) or 0
-- DRAWN=zoom,x,z: the map drawn by hand, and what of it is seen.
local drawnView: any = nil
if process.env.DRAWN then
	local part = string.split(process.env.DRAWN, ",")
	drawnView = { zoom = tonumber(part[1]), x = tonumber(part[2]) or 141, z = tonumber(part[3]) or 156 }
end
local map: any = nil
if scene == "map" then
	map = {
		x = 36 * scale,
		y = 84 * scale,
		w = width - 72 * scale,
		h = height - 158 * scale,
		s = scale,
		night = night,
		pencil = "loot",
		drawn = {
			{ who = 1, marks = { { x = 30, z = 120, kind = "loot" }, { x = 180, z = 60, kind = "cross" } } },
			{
				who = 2,
				name = "Mika",
				marks = { { x = 95, z = 20, kind = "meet" }, { x = -20, z = 260, kind = "danger" } },
			},
		},
		chart = harness.shared("Map/Charts").get("station_street"),
		view = drawnView,
		ways = {
			{ name = "Cut Fence", x = -78, z = -93, open = true, note = "Open" },
			{ name = "Freight Gate", x = -79, z = -43, open = true, lacks = true, note = "Needs a key" },
			{ name = "Roadblock", x = 16, z = 421, open = true, note = "You have 3,000 Marks" },
			{ name = "Bus Stop", x = 357, z = 14, open = true, note = "Open" },
			{ name = "Smuggler's Tunnel", x = -61, z = 337, open = true, note = "Open" },
		},
		quests = if not harness.shared("Features").quests
			then {}
			else {
				{
					text = "Find Dagmar's book on the counter of Dagmar's Market, and bring it back",
					count = "0/1",
					x = -12,
					z = 303,
				},
				{
					text = "Take a picture in the burnt house in Station Street",
					count = "0/1",
					x = 48,
					z = 311,
				},
				{ text = "Kill 10 drifters", count = "4/10" },
			},
	}
end
local sheets = InventorySheet.build(layout, {
	map = map,
	night = night,
	chart = true,
	health = health,
	width = width,
	height = height,
	money = if lobby then 184500 else nil,
	meters = meters,
	scroll = {},
	device = if screen < 1200 then "touch" else "mouse",
})
-- One sheet for the picture. Nothing is scrolled, so nothing is cut off.
local all: { any } = table.clone(sheets.back)
for name, sheet in sheets.columns do
	local column = layout.columns[name]
	for _, element in sheet do
		element.x += column.x
		element.y += column.y
		table.insert(all, element)
	end
end
for _, element in sheets.fixed do
	table.insert(all, element)
end
for _, element in all do
	element.x -= pan
end
-- What lies over the page: a window, a menu, a word at the mouse.
local function over(sheet: { any })
	table.move(sheet, 1, #sheet, #all + 1, all)
end
local function tile(id: string, column: string): any
	for _, each in layout.tiles do
		if each.item.id == id and each.column == column then
			return each
		end
	end
	error(`no {id} there`)
end
local roots = { [me.uid] = me }
for _, root in others do
	roots[root.uid] = root
end
if scene == "inspect" then
	local id = process.args[7] or "carrier_drift3"
	local item = tile(id, "other").item
	local out = Inspect.solve({
		width = screen,
		height = height,
		scale = scale,
		item = item,
		other = Compare(me, item),
		needs = { "For your hideout: 1 more", "On your wanted list" },
		uses = Uses.lines(item.id),
		x = 560 * scale,
		device = "mouse",
		solid = process.args[8] ~= nil,
	})
	over(out.sheet)
	if process.args[8] then
		-- The item, turned, from icon.py: the game draws the real model there.
		local e = table.clone(out.stage)
		e.picture, e.pad = process.args[8], 0.1
		over({ e })
	end
elseif scene == "case-menu" or scene == "labels" then
	local at = tile("case_items", "other")
	over((Choices.solve({
		width = screen,
		height = height,
		scale = scale,
		x = at.x,
		y = at.y,
		item = at,
		name = if scene == "labels" then "What is in it" else at.name,
		choices = if scene == "labels"
			then Moves.labels(at.root, at.item)
			else Moves.choices(roots, me.uid, at.root, at.item),
		why = {},
		keys = true,
	})))
elseif scene == "menu" then
	local at = tile("mag_ar556_30", "other")
	for _, each in layout.tiles do
		if each.column == "other" and each.item.id == at.item.id and #each.item.rounds < 30 then
			at = each
		end
	end
	local list = Moves.choices(roots, me.uid, at.root, at.item)
	local why = {}
	for i, choice in list do
		local ask = choice.ask
		why[i] = if ask.problem then Reasons(ask.problem, ask.item, ask.onto, me) else nil
	end
	over((Choices.solve({
		width = screen,
		height = height,
		scale = scale,
		x = at.x + at.w * 0.6,
		y = at.y + at.h * 0.4,
		item = at,
		name = at.name,
		choices = list,
		why = why,
		keys = true,
	})))
elseif scene == "split" then
	over((Split.solve({
		width = screen,
		height = height,
		scale = scale,
		id = "ammo_556_fmj",
		title = "Split",
		count = 22,
		most = 59,
		all = 60,
		keys = true,
	})))
elseif scene == "why" then
	-- Rounds of another caliber held over a magazine.
	local onto = tile("mag_ar556_30", "carried")
	local item = new("ammo_9mm_fmj", 50)
	local x, y, cell = onto.x + onto.w / 2, onto.y + onto.h / 2, layout.cell
	over({
		{ x = onto.x, y = onto.y, w = onto.w, h = onto.h, fill = Look.bad, fade = 0.6 },
		{ x = x - cell / 2, y = y - cell / 2, w = cell, h = cell, fill = Look.bone, fade = 0.7 },
		{ x = x - cell / 2, y = y - cell / 2, w = cell, h = cell, picture = item.id, pad = 0.1 },
	})
	over(
		Tip(
			screen,
			height,
			scale,
			x,
			y,
			{ { text = Reasons("caliber", item, onto.item, me), colour = Look.bad, bold = true } }
		)
	)
end
if scene == "sets" then
	local Outfits = harness.shared("Inventory/Outfits")
	local OutfitShop = harness.shared("Traders/OutfitShop")
	local SetsLayout = harness.shared("Menu/SetsLayout")
	local stash = others[1]
	local function dressed(worn: { [string]: any }, rig: { any }, pack: { any }, pockets: { any }): any
		local one = new("@person")
		one.parts = worn
		fill(worn.rig, rig)
		fill(worn.backpack, pack)
		fill(one, pockets)
		return assert(Outfits.of(one))
	end
	local quiet = build("ar556_sentry", "mag_ar556_30", {
		{ "optic", "optic_4x_tube" },
		{ "muzzle", "supp_556" },
		{ "handguard/bottom", "grip_vert_post" },
	})
	local far = dressed({
		primary = gun("vd54_steppe", 10),
		holster = gun("k45p_thorn", 7),
		rig = new("rig_grimwald_t56"),
		backpack = new("daypack"),
	}, { new("ammo_762x54_fmj", 20) }, { new("water_bottle"), new("medkit_field") }, { new("bandage") })
	local night = dressed(
		{
			primary = quiet,
			rig = new("rig_grimwald_harrier"),
			armor = new("carrier_drift3"),
			helmet = new("helmet_varrow_hc"),
			headset = new("headset_strake_freeman"),
			face = new("face_strake_m50"),
			backpack = new("pack_grimwald_trizip"),
		},
		{ mag(30), mag(30), mag(30), mag(30), new("grenade_flash"), new("grenade_smoke") },
		{ new("ammo_556_fmj", 60), new("water_bottle"), new("chocolate_bar"), new("medkit_field") },
		{ new("bandage"), new("tourniquet"), new("painkillers") }
	)
	local sets = { assert(Outfits.of(me)), night, far }
	local account = { stash = stash, traders = {}, progress = harness.shared("Progress/Quests").new() }
	local plans = {}
	for i, set in sets do
		plans[i] = OutfitShop.plan(me, account :: any, set, 1000)
	end
	all = SetsLayout.solve({
		width = screen,
		height = height,
		scale = scale,
		person = me,
		money = 184500,
		chart = true,
		sets = sets,
		plans = plans,
		chosen = tonumber(process.args[7]) or 2,
		asked = nil,
		notice = nil,
	}).sheet
end
fs.writeFile(
	process.args[1],
	draw(
		all,
		screen,
		height,
		if not lobby
			then "#69706a url(field.png) center/100% 100%"
			else if scene == "sets"
				then "#000 url(empty.png) center/100% 100%"
				else "#000 url(gear.png) center/100% 100%",
		icons
	)
)
