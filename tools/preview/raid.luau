--!strict
-- Draws the raid and lobby screens without Studio, from the same layouts the
-- game uses: lune run tools/preview/raid <folder> [width] [height] [folder with icons]
local fs = require("@lune/fs")
local process = require("@lune/process")
local draw = require("./sheet")
local harness = require("../../tests/harness")
local CreateLayout = harness.shared("Menu/CreateLayout")
local Traders = harness.shared("Traders")
local CalloutLayout = harness.shared("Menu/CalloutLayout")
local Compass = harness.shared("Raid/Compass")
local Body = harness.shared("Health/Body")
local Keys = harness.shared("Keys")
local Daily = harness.shared("Progress/Daily")
local Here = harness.shared("Map/Here")
local HudLayout = harness.shared("Raid/HudLayout")
local MateLayout = harness.shared("Raid/MateLayout")
local Intro = harness.shared("Intro")
local Items = harness.shared("Items")
local Inventory = harness.shared("Inventory")
local Kit = harness.shared("Inventory/Kit")
local Injuries = harness.shared("Health/Injuries")
local Levels = harness.shared("Progress/Levels")
local LobbyLayout = harness.shared("Raid/LobbyLayout")
local PlayerLayout = harness.shared("Progress/PlayerLayout")
local QuestLayout = harness.shared("Progress/QuestLayout")
local Quests = harness.shared("Progress/Quests")
local Record = harness.shared("Progress/Record")
local Settings = harness.shared("Settings")
local SettingsLayout = harness.shared("Menu/SettingsLayout")
local Care = harness.shared("Health/Care")
local Treat = harness.shared("Health/Treat")
local HandbookLayout = harness.shared("Menu/HandbookLayout")
local UniformLayout = harness.shared("Wear/UniformLayout")
local Smith = require("../../tests/smith")
local Vector3 = harness.Vector3

local folder = process.args[1]
local width, height = tonumber(process.args[2]) or 1920, tonumber(process.args[3]) or 1080

local icons = process.args[4] -- <item id>.png, from icon.py

local function save(name: string, sheet: any, back: string)
	fs.writeFile(`{folder}/{name}.html`, draw(sheet, width, height, back, icons))
end

-- The place behind the menu, from tools/map/render.py.
local TUNNEL = "#000 url(menu.png) center/100% 100%"
-- A picture of the game when there is one in the folder.
local GAME = "url(game.jpg) center/cover, linear-gradient(#8d99a0,#6d7466 55%,#4c4f3f)"

local function hud(name: string, more: { [string]: any }, back: string?)
	local view: any = {
		width = width,
		height = height,
		now = 0,
		phase = "running",
		here = 11,
		expected = 16,
		place = "Lower Town",
		when = "Day, 15:20",
		waited = 24,
		mates = {},
		endsAt = 1724,
		showing = false,
		has = false,
		quests = {},
		news = {},
		gained = 0,
		xp = 9400,
		status = { bodyFade = 1, stance = "stand", legs = 100, arms = 100 },
		exits = { { id = "rail_tunnel", position = Vector3.new(960, 0, -240), open = true } },
	}
	for key, value in more do
		view[key] = value
	end
	save(name, HudLayout.solve(view), back or GAME)
end

local hurt = Body.new()
hurt.parts.leftArm.hp, hurt.parts.leftArm.heavy = 21, true
hurt.parts.rightLeg.hp = 0
hurt.parts.stomach.hp, hurt.parts.stomach.light = 48, true
hurt.water, hurt.pain = 20, 5

hud("hud-treating", {
	status = {
		body = hurt,
		bodyFade = 0,
		stance = "prone",
		legs = 100,
		arms = 100,
		prompt = "[F]  Search body",
		using = { name = "Medrow field trauma kit", share = 0.6 },
	},
})
-- Under fire: one press treats a wound after the other, in the last minute.
do
	local body = Body.new()
	body.parts.leftLeg.hp, body.parts.leftLeg.light = 34, true
	body.parts.rightArm.hp, body.parts.rightArm.broken = 22, true
	local ways = {
		{ id = "rail_tunnel", position = Vector3.zero, open = true },
		{ id = "south_checkpoint", position = Vector3.zero, open = true, has = true },
		{ id = "freight_gate", position = Vector3.zero, open = true },
		{ id = "radio_mast", position = Vector3.zero, open = false },
	}
	local function pressed(name: string, more: { [string]: any }, left: number, night: boolean?)
		local status: { [string]: any } =
			{ body = body, bodyFade = 0, stance = "crouch", legs = 38, arms = 80 }
		for key, value in more do
			status[key] = value
		end
		local dark = "linear-gradient(rgba(3,5,9,.9),rgba(3,5,9,.9)), " .. GAME
		local view =
			{ status = status, showing = true, endsAt = left, exits = ways, night = if night then 1 else 0 }
		hud(name, view, if night then dark else nil)
	end
	local plan = Treat.plan(body, Items.get("bandage").medical, 1)
	pressed("hud-care", { using = { name = Care.words("bandage", plan), share = 0.55 } }, 52)
	pressed("hud-care-night", { using = { name = Care.words("bandage", plan), share = 0.55 } }, 52, true)
	hud("hud-sky", {
		status = { bodyFade = 1, stance = "stand", legs = 100, arms = 100 },
		showing = true,
		endsAt = 2095,
		arrived = 4,
		name = "ErenYfy",
		exits = ways,
		news = { "The last train leaves in 5 minutes" },
	}, "linear-gradient(#c3c6bd,#aeb0a4)")
	pressed("hud-nothing", { grenade = { text = Care.none(body), fade = 0 } }, 640)
end
do
	local arm = Body.new()
	arm.parts.leftArm.hp, arm.parts.leftArm.light = 31, true
	for _, hint in harness.shared("Raid/Reminders").LIST do
		local wounds = hint.id == "wounds"
		hud(`hud-hint-{hint.id}`, {
			status = {
				body = if wounds then arm else Body.new(),
				bodyFade = if wounds then 0 else 1,
				stance = "stand",
				legs = 100,
				arms = 100,
				hint = hint.text,
			},
		})
	end
end
local haul = {}
for i, id in
	{
		"gold_chain",
		"data_drive",
		"medkit_field",
		"marks",
		"surgery_kit",
		"old_watch",
		"car_battery",
		"painkillers",
		"wrench_adjust",
		"tourniquet",
		"duct_tape",
		"bandage",
		"pliers",
		"spark_plugs",
	}
do
	if Items.get(id) then
		table.insert(haul, { id = id, count = if id == "marks" then 4200 else 1, worth = 90000 // i ^ 2 })
	end
end
hud("hud-waiting", {
	phase = "waiting",
	here = 11,
	outlook = 1,
	mates = {
		{ name = "ErenYfy", here = true },
		{ name = "Mika", here = true },
		{ name = "Jonas", here = false },
	},
}, "#000 url(outlook.png) center/cover")
hud("hud-counting", {
	phase = "waiting",
	here = 12,
	outlook = 1,
	now = 100,
	startsAt = 104,
	mates = {
		{ name = "ErenYfy", here = true },
		{ name = "Mika", here = true },
		{ name = "Jonas", here = true },
	},
}, "#000 url(outlook.png) center/cover")
hud("hud-practice", {
	arrived = 3,
	practice = true,
	name = "ErenYfy",
	now = 1_798_646_000,
	endsAt = 1_798_648_096,
}, "#000 url(street.png) center/cover")
hud("hud-arrived", {
	arrived = 3,
	name = "ErenYfy",
	now = 1_798_646_000,
	endsAt = 1_798_648_096,
}, "#000 url(street.png) center/cover")
hud("hud-slow", { black = 1, shut = 4, got = 140, all = 190 }, "#000")
hud("hud-early", { exit = { id = "rail_tunnel", status = "open", leaveAt = 3.4, early = true } })
hud("hud-clock", { showing = true, exit = { id = "rail_tunnel", status = "open", leaveAt = 3.4 } })
hud("hud-quests", {
	showing = true,
	status = {
		body = hurt,
		bodyFade = 0,
		stance = "crouch",
		legs = 60,
		arms = 20,
		gun = { main = "More than half", note = "one in the chamber  ·  2 spares  ·  Semi" },
		grenade = { text = "Frag, 2", fade = 0 },
	},
	quests = {
		{ text = "Kill 5 enemies with headshots", count = "2/5" },
		{ text = "Get out through the Canal Barge", count = "0/1" },
		{ text = "Medrow field trauma kit: leave it behind the gas station counter", count = "0/1" },
	},
	news = { "Clean Work  ·  Kill 5 enemies with headshots  ·  2/5", "Level 7" },
	spot = { item = "medkit_field", photo = false, has = true, doneAt = 2, takes = 5 },
})
hud("hud-pay", { has = true, exit = { id = "south_checkpoint", status = "pay" } })
hud("hud-locked", { exit = { id = "freight_gate", status = "key" } })
hud("hud-pickup", { exit = { id = "radio_mast", status = "coming", changesAt = 42 } })
local kills = {}
for i, kill in
	{
		{ "A drifter", "drifter", 212, "thorax", 31, "Vostrel AR-556 Sentry" },
		{ "A miner", "drifter", 388, "head", 64, "Vostrel AR-556 Sentry" },
		{ "Old_Wolf_77", "player", 641, "head", 118, "Vostrel AR-556 Sentry" },
		{ "A drifter", "drifter", 655, "stomach", 12, "Brannoch K-45P Thorn" },
		{ "Lena", "player", 902, "thorax", 47, "Vostrel AR-556 Sentry" },
		{ "The Foreman", "foreman", 1120, "head", 22, "Vostrel AR-556 Sentry" },
		{ "A guard", "guard", 1141, nil, nil, "Fragmentation grenade" },
	} :: { any }
do
	table.insert(kills, {
		name = kill[1],
		who = kill[2],
		player = kill[2] == "player",
		at = kill[3],
		zone = kill[4],
		metres = kill[5],
		weapon = kill[6],
		xp = harness.shared("Progress/Levels").kill(kill[2], kill[4] == "head"),
	})
end
local function things(list: { any }): { any }
	local finds = {}
	for _, one in list do
		local new = Traders.make(one[1], function()
			return ""
		end)
		table.insert(finds, { id = one[1], count = one[2] or 1, worth = Traders.value(new) * (one[2] or 1) })
	end
	table.sort(finds, function(a, b)
		return a.worth > b.worth
	end)
	return finds
end
local death = {
	reason = "Shot 5 times",
	zone = "head",
	shown = 1,
	tale = {
		name = "Halvorsen",
		weapon = "Varnhold VK-47 Bastion",
		level = 12,
		metres = 42,
		from = "Behind you, north-east, from above",
		you = { head = 1, thorax = 2, leftArm = 1 },
		them = { stomach = 1, rightLeg = 1 },
		others = 1,
	},
}
for page = 0, 4 do
	hud(`hud-died-{page}`, {
		open = 1,
		page = page,
		name = "ErenYfy",
		mark = { x = width * 0.674, y = height * 0.4, text = "Halvorsen" },
		death = death,
		result = {
			outcome = "died",
			time = 1187,
			players = 2,
			enemies = 5,
			kills = kills,
			found = 0,
			haul = {},
			place = "Lower Town",
			loss = {
				gone = things({
					{ "gold_chain" },
					{ "data_drive" },
					{ "car_battery" },
					{ "medkit_field" },
					{ "old_watch" },
					{ "marks", 4200 },
					{ "ammo_556_fmj", 90 },
					{ "wrench_adjust" },
					{ "duct_tape" },
					{ "pliers" },
					{ "spark_plugs" },
					{ "bandage", 2 },
					{ "tourniquet" },
					{ "splint_alu" },
					{ "painkillers" },
					{ "copper_wire" },
				}),
				insured = things({
					{ "ar556_sentry" },
					{ "k45p_thorn" },
					{ "helmet_clearholt_warden" },
					{ "headset_strake_freeman" },
					{ "carrier_strake_op6" },
					{ "rig_grimwald_harrier" },
					{ "pack_grimwald_trizip" },
					{ "mag_ar556_30", 3 },
				}),
				kept = things({ { "surgery_kit" }, { "silver_coin", 2 }, { "capacitors" } }),
			},
			backAt = 62,
			mates = if page < 2 then 1 else 0,
			squad = {
				{ id = 2, name = "Mara Voss-Hollmann", how = "in" },
				{ id = 3, name = "Jonas", how = "died" },
			},
		},
		gained = 2380,
	})
end
hud("hud-died-first", {
	open = 1,
	page = 2,
	name = "ErenYfy",
	death = death,
	result = {
		outcome = "died",
		time = 118,
		players = 0,
		enemies = 0,
		kills = {},
		found = 0,
		haul = {},
		place = "Lower Town",
		loss = {
			gone = things({
				{ "vk47_bastion" },
				{ "ammo_556_fmj", 120 },
				{ "bandage" },
				{ "daypack" },
				{ "mag_ar556_30", 4 },
				{ "medkit_pocket" },
				{ "rig_grimwald_t56" },
				{ "tourniquet" },
				{ "vest_soft" },
			}),
			insured = {},
			kept = {},
		},
		backAt = 62,
		mates = 0,
	},
	gained = 0,
})
hud("hud-missing", {
	open = 1,
	result = {
		outcome = "missing",
		time = 2100,
		players = 0,
		enemies = 0,
		found = 0,
		haul = {},
		backAt = 25,
		mates = 0,
	},
})
hud("hud-died-drifter", {
	open = 1,
	page = 1,
	name = "ErenYfy",
	death = { reason = "Bled out", shown = 1 },
	result = {
		outcome = "died",
		time = 312,
		players = 0,
		enemies = 1,
		found = 0,
		haul = {},
		place = "Lower Town",
		standing = 1.4,
		backAt = 25,
		mates = 0,
	},
})
-- What that raid taught them.
local grown
do
	local Quests, Mastery = harness.shared("Progress/Quests"), harness.shared("Progress/Mastery")
	local Growth, Skills = harness.shared("Progress/Growth"), harness.shared("Progress/Skills")
	local one = Quests.new()
	one.record.guns = { ar556_sentry = Mastery.LEVELS[2].kills - 3, k45p_thorn = 2 }
	for id, level in { endurance = 12.4, recoil = 8.9, search = 20.2, medic = 5.5 } do
		one.skills[id] = { points = Skills.start(level // 1) + level % 1 * 100, day = 1 }
	end
	one.quests = { qm_first = { counts = { 1 } }, qm_shift = { counts = { 0, 0 } } }
	local mark = Growth.mark(one)
	for id, points in { endurance = 31, recoil = 40, search = 45, strength = 22 } do
		one.skills[id] = { points = points + (if one.skills[id] then one.skills[id].points else 0), day = 1 }
	end
	one.record.guns.ar556_sentry += 5
	one.record.guns.k45p_thorn += 1
	one.quests.qm_first.counts[1], one.quests.qm_shift.counts[2] = 3, 1
	grown = Growth.since(mark, one)
end
for page = 1, 4 do
	hud(`hud-out-{page}`, {
		open = 1,
		page = page,
		name = "ErenYfy",
		result = {
			outcome = "extracted",
			exit = "Bus Stop",
			time = 1312,
			players = 2,
			enemies = 5,
			kills = kills,
			found = 184300,
			haul = haul,
			new = { "data_drive", "surgery_kit", "car_battery", "spark_plugs" },
			backAt = 62,
			mates = if page == 1 then 1 else 0,
			squad = { { id = 2, name = "Mika", how = "in" }, { id = 3, name = "Jonas", how = "lost" } },
		},
		gained = 10060,
		grown = grown,
	})
end
hud("hud-practised", {
	open = 1,
	page = 1,
	name = "ErenYfy",
	result = {
		outcome = "extracted",
		exit = "Bus Stop",
		time = 914,
		players = 0,
		enemies = 4,
		kills = {},
		found = 21300,
		haul = {},
		practice = true,
		backAt = 62,
		mates = 0,
		squad = { { id = 2, name = "Mika", how = "out" } },
	},
	gained = 800,
})
hud("hud-through", {
	open = 1,
	page = 1,
	name = "ErenYfy",
	result = {
		outcome = "extracted",
		exit = "Bus Stop",
		time = 214,
		players = 0,
		enemies = 1,
		kills = {},
		found = 21300,
		haul = {},
		through = true,
		backAt = 62,
		mates = 0,
		squad = { { id = 2, name = "Mika", how = "out" } },
	},
	gained = 260,
})

local uids = 0
local function newUid(): string
	uids += 1
	return `u{uids}`
end
-- One as it comes off the shelf.
local function whole(id: string): any
	return harness.shared("Traders").make(id, newUid)
end
local person, stash = Inventory.new("@person", newUid()), Inventory.new("@stash", newUid())
Kit.give(person, stash, newUid)
for slot, id in { holster = "k45p_thorn", helmet = "helmet_varrow_hc" } do
	person.parts[slot] = whole(id)
end

local lobby: any = {
	me = 1,
	leader = 1,
	squad = {
		{ id = 1, name = "Player_One", soldier = "Bjorn", level = 6, ready = false, away = false },
		{
			id = 2,
			name = "Mika_the_Long_Name99",
			soldier = "Mara Voss-Hollmann",
			level = 9,
			ready = true,
			away = false,
		},
		{ id = 3, name = "Jonas", level = 4, ready = false, away = true },
	},
	invites = { { id = 4, name = "Tariq", level = 12 } },
	others = {
		{ id = 5, name = "Lena", level = 3, asked = true },
		{ id = 6, name = "Sam", level = 21, asked = false },
		{ id = 7, name = "Halvorsen", level = 7, asked = false },
	},
}
local screen: any = {
	width = width,
	height = height,
	now = 7200,
	loaded = true,
	xp = 9400,
	person = person,
	money = 184500,
	late = false,
	knows = true,
	notes = { stash = "Injured", hideout = "2 ready", messages = "3 new" },
}
local Looks = harness.shared("Wear/Looks")
save(
	"create",
	CreateLayout.solve({ width = width, height = height, look = Looks.DEFAULT, name = "Kessler" }),
	"#000"
)
screen.name = "ErenYfy"
local MAIN = "#000 url(back-main.png) center/100% 100%"
save("lobby-home", LobbyLayout.solve(lobby, screen), "#000 url(back-main-1.png) center/100% 100%")
save(
	"lobby-return",
	harness.shared("Raid/ReturnLayout").solve({
		width = width,
		height = height,
		scale = harness.shared("Menu/Zoom").scale(width, height),
		left = 1127,
		sure = false,
		going = false,
		place = "Lower Town",
	}),
	TUNNEL
)
-- An invite over other pages, whose pictures are made before.
save("invite", LobbyLayout.invite(lobby, width, height), "#000 url(../ptr/traders-buy.png) center/100% 100%")
save(
	"invite-steps",
	LobbyLayout.invite(lobby, width, height, true),
	"#000 url(go-where.png) center/100% 100%"
)
do
	local new: any, shown = table.clone(lobby), table.clone(screen)
	new.invites, new.drifter = {}, { standing = 0, readyAt = 0 }
	new.squad = { lobby.squad[1] }
	shown.xp, shown.notes, shown.money = 0, {}, 60000
	save("lobby-new", LobbyLayout.solve(new, shown), MAIN)
	shown.xp, shown.brought, shown.notes = 320, 6, { messages = "1 new" }
	save("lobby-drifter", LobbyLayout.solve(new, shown), MAIN)
	local Inventory, count = harness.shared("Inventory"), 0
	local function uid(): string
		count += 1
		return `kit{count}`
	end
	shown.person, shown.brought, shown.fell = Inventory.new("@person", uid()), 0, true
	harness.shared("Inventory/Kit").give(shown.person, Inventory.new("@stash", uid()), uid)
	shown.notes = {}
	save("lobby-fell", LobbyLayout.solve(new, shown), MAIN)
	shown.fell = false
	shown.early = {
		sale = {
			trader = "tinker",
			name = "Tinker",
			uids = { "a", "b", "c", "d" },
			total = 18400,
			currency = "Marks",
		},
	}
	save("lobby-sell", LobbyLayout.solve(new, shown), MAIN)
	shown.early = { first = true, room = { id = "door", name = "Main door" } }
	save("lobby-room", LobbyLayout.solve(new, shown), MAIN)
end

-- Going in, step by step. Behind it stand pictures of the tunnel, if there are any.
local pack = Inventory.new("@person", newUid())
local rest = Inventory.new("@stash", newUid())
Kit.give(pack, rest, newUid)
Inventory.walk(pack, function(item: any)
	item.issued = nil -- as if it was all bought
	return false
end)
for slot, id in { holster = "k45p_thorn", helmet = "helmet_clearholt_warden", armor = "carrier_strake_op6" } do
	pack.parts[slot] = whole(id)
end
local side = Inventory.new(harness.shared("Inventory/LootRoll").magazineFor("k45p_thorn").id, newUid())
side.rounds = table.create(7, "ammo_45_fmj")
pack.parts.holster.parts = { magazine = side }
screen.person = pack
screen.now = 1_798_646_000
screen.money, screen.place = 184500, "station_street"
local two: any = table.clone(lobby)
two.invites = {}
two.squad = { { id = 1, name = "ErenYfy", level = 6, ready = false, away = false } }
two.drifter = { standing = 1.4, readyAt = 0 }
local function go(name: string, view: any, more: { [string]: any })
	local shown = table.clone(screen)
	for key, value in more do
		shown[key] = value
	end
	save(name, LobbyLayout.solve(view, shown), `#000 url(back-{name}.png) center/100% 100%`)
end
go("go-who", two, { step = "who" })
go("go-where", two, { step = "where" })
two.practice = true
go("go-where-practice", two, { step = "where" })
go("go-where-practice-dark", two, { step = "where", late = true })
go("go-ready-practice", two, { step = "ready" })
two.practice = nil
go("go-closed", two, { step = "where", place = "clinic", drifts = true })
two.squad = {
	two.squad[1],
	{ id = 2, name = "Mika", level = 9, ready = true, away = false },
	{ id = 3, name = "Jonas", level = 4, ready = true, away = false },
}
go("go-ready", two, { step = "ready" })
local solo = table.clone(two)
solo.squad, solo.invites = { two.squad[1] }, {}
for name, step in { ["go-ready-friends"] = "ready", ["lobby-friends"] = "" } do
	go(name, solo, {
		step = if step ~= "" then step else nil,
		friends = {
			{ id = 11, name = "Tariq", raid = false },
			{ id = 12, name = "mika_2011", raid = true },
		},
	})
end
go("go-ready-card", two, {
	step = "ready",
	stranger = 2,
	card = {
		id = 2,
		name = "mika_2011",
		soldier = "Mika",
		level = 9,
		raids = 41,
		outs = 23,
		enemies = 96,
		players = 12,
		seconds = 41000,
		awards = 6,
		most = 9,
		streak = 5,
		gun = "ar556_sentry",
		gunKills = 51,
	},
})
go(
	"go-ready-fill",
	two,
	{ step = "ready", refill = { open = 3, rounds = 74, lacks = 0, bought = 38, price = 3420 } }
)
local dead = Inventory.new("@person", newUid())
dead.parts = {}
go("go-ready-again", two, {
	step = "ready",
	person = dead,
	went = harness.shared("Inventory/Outfits").of(pack),
	again = { worn = false, lacking = {}, marks = {}, buys = { 1, 2 }, price = 96240, never = {} },
})
-- After a hard raid: a vest shot through and half the rounds gone.
local tired = Inventory.copy(pack);
(tired.parts :: any).armor.durability = 17
Inventory.walk(tired, function(item: any)
	if item.id == "mag_ar556_30" then
		item.rounds = table.create(12, "ammo_556_fmj")
	end
	return false
end)
local thin = Inventory.copy(pack)
thin.grids = Inventory.new("@person", newUid()).grids
if thin.parts then
	thin.parts.rig, thin.parts.backpack = Inventory.new("rig_grimwald_t56", newUid()), nil :: any
end
go("go-ready-thin", two, { step = "ready", person = thin, fixes = { care = 2500, spare = 6900 } })
go("go-ready-worn", two, {
	step = "ready",
	refill = { open = 4, rounds = 72, lacks = 0, bought = 38, price = 3420 },
	person = tired,
	damage = { count = 2, worst = "carrier_strake_op6", left = 0.38, price = 8450 },
})
go("go-where-dark", two, { step = "where", late = true })
go("go-ready-dark", two, { step = "ready", late = true })
go("go-where-dusk", two, { step = "where", now = screen.now + 1300 })
local bare = Inventory.new("@person", newUid())
local pain = Body.new()
pain.parts.leftLeg.hp, pain.parts.leftLeg.broken = 21, true
go("go-missing", lobby, {
	step = "ready",
	person = bare,
	injuries = { state = Injuries.after(pain, 20, screen.now - 200), speed = 1 },
})
two.queue = { leavesAt = screen.now + 37, players = 6, going = false, late = false }
go("go-waiting", two, { step = "ready" })
do -- two friends: before the raid, and home again in different lobbies
	local pair: any, mine =
		table.clone(two), { id = 1, name = "ErenYfy", level = 6, ready = false, away = false }
	local mika = { id = 2, name = "Mika", level = 9, ready = false, away = false }
	pair.queue, pair.squad = nil, { mine, mika }
	local BACK = "#000 url(back-go-ready.png) center/100% 100%"
	local function pairs2(name: string, back: string, more: { [string]: any })
		local shown = table.clone(screen)
		for key, value in more do
			shown[key] = value
		end
		save(name, LobbyLayout.solve(pair, shown), back)
	end
	pairs2("two-waits", MAIN, { notice = "Mika is in your squad now", news = true })
	pairs2("two-leader", BACK, { step = "ready", notice = "Mika isn't ready any more", news = true })
	pair.leader, pair.squad = 2, { mika, mine }
	pairs2("two-member", MAIN, {})
	pair.squad = { mika, mine, { id = 3, name = "Jonas", level = 4, ready = true, away = false } }
	pairs2("two-member-ready", BACK, { step = "ready" })
	local gone: any = { id = 2, name = "Mika", level = 9, ready = false, away = true, elsewhere = true }
	pair.leader, pair.follow, pair.squad = 1, 2, { gone, mine }
	pairs2("two-apart", MAIN, {})
	pairs2("two-apart-ready", BACK, { step = "ready" })
	save(
		"two-news",
		LobbyLayout.invite(pair, width, height, false, "Mika is ready. You can start", true),
		"#000 url(../ptr/traders-buy.png) center/100% 100%"
	)
end

local progress: any = {
	skills = {
		endurance = { points = 700, day = 0 },
		recoil = { points = 2100, day = 0 },
	},
	xp = 9400,
	quests = {
		qm_first = { counts = { 3 }, done = true },
		qm_return = { counts = { 2 }, done = true },
		qm_clean = { counts = { 5 } },
		qm_restock = { counts = { 120, 1 } },
		ilse_bandages = { counts = { 3, 1 }, done = true },
	},
}
local savings = Inventory.new("@stash", newUid())
for id, count in { marks = 184500, ammo_556_fmj = 60 } do
	local item = whole(id)
	item.count = count
	Inventory.add(savings, item)
end
-- Somebody in the middle of it, with something from every trader.
local busy: any = Quests.new()
busy.xp = Levels.start(10) + 2300
for _, id in
	{
		"qm_first",
		"qm_return",
		"qm_clean",
		"qm_restock",
		"qm_town",
		"qm_truck",
		"qm_quiet",
		"ilse_bandages",
		"ilse_meals",
		"ilse_kitchen",
		"ilse_shop",
		"tinker_magazines",
		"tinker_scrap",
		"tinker_coffee",
		"broker_deposit",
		"broker_vices",
	}
do
	busy.quests[id] = { counts = {}, done = true }
end
local QUESTS_AT = 1_798_113_600 + 66_000
local today = Daily.offered(QUESTS_AT)
for id, counts in
	{
		qm_station = { 1, 2, 0 },
		qm_loud = { 3 },
		ilse_pain = { 2, 1 },
		tinker_signal = { 1, 0 },
		broker_toll = { 0 },
		broker_fire = { 0, 0 },
		[today[1].id] = { 1 },
		[today[4].id] = { 2 },
	} :: { [string]: { number } }
do
	busy.quests[id] = { counts = counts }
end
for id, count in { bandage = 2, medkit_pocket = 1, painkillers = 1 } do
	for _ = 1, count do
		local item = whole(id)
		item.found = true
		Inventory.add(savings, item)
	end
end
local quests: any = {
	width = width,
	height = height,
	unix = QUESTS_AT,
	progress = busy,
	stash = savings,
	chart = harness.shared("Map/Charts").get("station_street"),
	news = {},
}
-- The town as it is put together from its three parts.
local TOWN: { [string]: any } = {
	Places = "station_street,miners_flats,station",
	At_station_street = harness.CFrame.new(0, -9.81, 373) * harness.CFrame.Angles(0, math.pi / 2, 0),
	At_miners_flats = harness.CFrame.new(290, -15, 0),
}
Here.set(function(attribute)
	return TOWN[attribute]
end)
-- The trader's face behind the hole is <folder>/face-<trader>.png, a square.
local function face(trader: string): string
	local s = math.min(width / 1920, height / 1080)
	local size = 200 * s
	return `#000 url(face-{trader}.png) {width - (36 + 740) * s}px {84 * s}px/{size}px {size}px no-repeat`
end
for name, more in
	{
		["quests-active"] = { chosen = "qm_station" },
		["quests-close"] = { chosen = "ilse_names" },
		["quests-map"] = { chosen = "broker_fire" },
		["quests-give"] = { chosen = "ilse_pain" },
		["quests-ready"] = { chosen = "qm_loud", news = { "Make room in your stash for the reward" } },
		["quests-new"] = { chosen = "tinker_radio", scroll = 352 },
		["quests-locked"] = { chosen = "ilse_truth", scroll = 900 },
		["quests-today"] = { filter = "open", trader = "tinker", chosen = today[4].id },
	} :: { [string]: any }
do
	local view = table.clone(quests)
	view.filter, view.scroll = "all", 0
	for key, value in more do
		view[key] = value
	end
	local shown = QuestLayout.shown(busy, view.filter, view.trader, view.chosen, view.unix)
	save(name, (QuestLayout.solve(view)), face(shown.trader))
end
-- The newer quests, with a gun that was ordered.
for name, chosen in
	{
		tinker = "tinker_order3",
		broker = "broker_till",
		quartermaster = "qm_sidearm",
		ilse = "ilse_tally",
	}
do
	local view = table.clone(quests)
	local further = Quests.new()
	further.xp = 160000
	for _, quest in Quests.list do
		if Quests.possible(quest.id) and quest.level < Quests.get(chosen).level then
			further.quests[quest.id] = { counts = {}, done = true }
		end
	end
	further.quests[chosen] = { counts = { 0, 0 } }
	view.progress, view.chosen, view.filter, view.scroll = further, chosen, "all", 0
	if name == "tinker" then
		local gun = Smith.build(Quests.get(chosen).tasks[1], "bh9_cicada", function()
			return true
		end)
		view.stash = Inventory.copy(savings)
		assert(Inventory.add(view.stash, gun) == nil)
		local other = Smith.build(Quests.get(chosen).tasks[1], "pp9_sable", function()
			return true
		end)
		assert(other and Inventory.add(view.stash, other) == nil)
	end
	if name == "tinker" then
		view.sure = true
		save("quests-street-sure", (QuestLayout.solve(view)))
		view.sure = nil
	end
	save(`quests-street-{name}`, (QuestLayout.solve(view)), face(name))
end
local record = Record.new()
progress.record = record
for who, count in { drifter = 214, cutter = 12, player = 31, guard = 9, foreman = 2, dispatcher = 1 } do
	record.kills[who] = count
end
record.raids, record.outs, record.seconds, record.heads, record.runs = 84, 47, 91200, 73, 6
record.bestStreak, record.bestFound, record.bestKills, record.farthest = 7, 412600, 11, 41
record.last = {
	{ outcome = "extracted", exit = "Bus Stop", time = 1312, kills = 5, found = 184300 },
	{ outcome = "extracted", exit = "Gate", time = 212, kills = 0, found = 21200, through = true },
	{ outcome = "died", time = 402, kills = 1, found = 0 },
	{ outcome = "extracted", exit = "Bus Stop", time = 1090, kills = 2, found = 71800 },
	{ outcome = "died", time = 866, kills = 4, found = 0 },
	{ outcome = "missing", time = 2100, kills = 6, found = 0 },
	{ outcome = "extracted", exit = "Bus Stop", time = 1721, kills = 7, found = 238900 },
	{ outcome = "died", time = 131, kills = 0, found = 0 },
	{ outcome = "extracted", exit = "Bus Stop", time = 1203, kills = 2, found = 58400 },
	{ outcome = "extracted", exit = "Bus Stop", time = 1466, kills = 4, found = 127500 },
}
record.missing, record.through = 4, 2
record.guns = {
	ar556_sentry = 71,
	vk47_bastion = 38,
	k45_bramble = 22,
	p9_warden = 14,
	b20_ansgar = 11,
	bh9_cicada = 9,
	m12_harrow = 6,
	k45p_thorn = 3,
	sw20_tanager = 1,
}
-- Somebody who has played for some weeks.
local grown: any = table.clone(busy)
grown.record, grown.xp = record, 268400
grown.skills = {
	endurance = { points = 2760, day = 100 },
	strength = { points = 700, day = 99 },
	recoil = { points = 3890, day = 100 },
	medic = { points = 1310, day = 98 },
	hands = { points = 1745, day = 96 },
	search = { points = 4620, day = 100 },
}
local me = {
	width = width,
	height = height,
	name = "ErenYfy",
	progress = grown,
	marks = 184500,
	day = 100,
}
save("player", PlayerLayout.solve(me), TUNNEL)
for tab, view in { skills = me, guns = me, awards = me, boards = me } do
	local shown: any = table.clone(view)
	shown.tab = tab
	shown.boards = { level = {}, outs = {}, players = {} }
	for i = 1, 15 do
		local row = { name = if i == 6 then "ErenYfy" else `Soldier_{i * 37}`, value = 0, me = i == 6 }
		for id, start in { level = 912000, outs = 1240, players = 865 } do
			local one = table.clone(row)
			one.value = start // (1 + i * 0.12)
			table.insert(shown.boards[id], one)
		end
	end
	save(`player-{tab}`, PlayerLayout.solve(shown), "#000")
end
do
	local none: any = table.clone(me)
	none.tab, none.boards = "boards", {}
	save("player-nobody", PlayerLayout.solve(none), "#000")
	-- Before the first raid.
	for _, tab in { "me", "skills", "guns", "awards" } do
		local first: any = table.clone(me)
		first.progress, first.marks = Quests.new(), 30000
		first.tab = if tab == "me" then nil else tab
		save(`player-new-{tab}`, PlayerLayout.solve(first), if tab == "me" then TUNNEL else "#000")
	end
end
save(
	"uniform",
	UniformLayout.solve("uniform_combat_multi", width, height, 184500),
	"#000 url(back-uni.png) center/100% 100%"
)

Inventory.walk(person, function(item: any)
	item.issued = nil -- as if it was all bought
	return false
end)
local money = Inventory.new("marks", newUid())
money.count = 184500
Inventory.add(stash, money)

local function found(id: string, count: number?): any
	local item = whole(id)
	item.count, item.found = count, true
	return item
end

local Hideout = harness.shared("Hideout")
local Handbook = harness.shared("Menu/Handbook")
local Needs = harness.shared("Progress/Needs")
local Traders = harness.shared("Traders")
-- Somebody who has been out about fifty times.
local brought: { [string]: boolean } = {}
for i, def in Items.list do
	local often = harness.shared("Inventory/LootRoll").rarity(def)
	local every = if often == "common"
		then 1
		elseif often == "uncommon" then 3
		elseif often == "rare" then 9
		else 40
	if i * 7 % 10 < 8 and i % every == 0 then
		brought[def.id] = true
	end
end
for name, id in
	{
		handbook = "vk47_bastion",
		["handbook-goods"] = "copper_wire",
		["handbook-ammo"] = "ammo_556_ap",
		["handbook-armor"] = "carrier_strake_op6",
		["handbook-part"] = "optic_holo_box",
	}
do
	local mark = Needs.marker(grown)
	save(
		name,
		HandbookLayout.solve({
			width = width,
			height = height,
			shelf = (Handbook.find(id)),
			item = Traders.make(id, newUid),
			scroll = 0,
			solid = false,
			wanted = false,
			marked = function(item: any)
				return mark(item), false
			end,
			have = if id == "copper_wire" then 3 else 0,
			brought = brought,
			progress = grown,
			home = Hideout.new(),
			lately = if id == "copper_wire"
				then { count = 86, mean = 1.12, low = 0.8, high = 1.4, days = {} }
				else nil,
			money = 184500,
			keys = true,
		}).sheet,
		"#000"
	)
end
do
	local Mail = harness.shared("Progress/Mail")
	local MailLayout = harness.shared("Progress/MailLayout")
	local Parcels = harness.shared("Economy/Parcels")
	local mail, day = Mail.new(), 1767200000
	local mine = Quests.new()
	local parcels = {}
	local function sync(ago: number)
		Mail.sync(mail, { progress = mine, traders = {}, parcels = parcels, now = day - ago })
	end
	local function done(id: string)
		mine.quests[id] = { counts = {}, done = true }
		mine.xp += Quests.get(id).reward.xp * 4
	end
	sync(3 * 86400)
	save(
		"messages-new",
		MailLayout.solve({
			width = width,
			height = height,
			unix = day,
			list = table.clone(mail.list),
			read = {},
			seen = 0,
			from = if mail.list[1] then mail.list[1].from else "quartermaster",
			up = 0,
			parcels = {},
			progress = mine,
			traders = {},
			marks = 30000,
		}).sheet,
		"#000"
	)
	done("qm_first")
	sync(2 * 86400)
	done("tinker_magazines")
	done("qm_return")
	sync(86400 + 5000)
	local rifle = Traders.make("ar556_sentry", newUid)
	local lost = { rifle, Traders.make("carrier_strake_op6", newUid), Traders.make("pack_assault", newUid) }
	table.insert(parcels, Parcels.new("insurance", lost, day - 600, "p1"))
	sync(3 * 3600)
	done("ilse_bandages")
	sync(5400)
	Mail.add(mail, {
		from = "market",
		kind = "sold",
		at = day - 2600,
		count = 34500,
		things = Mail.things({ Traders.make("optic_holo_box", newUid) }),
	})
	mine.xp += 9000
	sync(300)
	for name, from in { messages = "quartermaster", ["messages-insurance"] = "insurance" } do
		save(
			name,
			MailLayout.solve({
				width = width,
				height = height,
				unix = day,
				list = mail.list,
				read = { ilse = 99, broker = 99, [from] = 99 },
				seen = mail.n - 6,
				from = from,
				up = 0,
				parcels = parcels,
				progress = mine,
				traders = {},
				marks = 184500,
			}).sheet,
			"#000"
		)
	end
end
local Place = harness.shared("Hideout/Place")
local View = harness.shared("Hideout/View")
local HideoutLayout = harness.shared("Hideout/HideoutLayout")
local rooms = Hideout.new()
rooms.rooms = {
	stash = 3,
	generator = 2,
	workbench = 3,
	medical = 2,
	water = 2,
	door = 2,
	light = 2,
	vents = 2,
	heat = 2,
	washroom = 1,
	kitchen = 1,
	range = 1,
	rest = 1,
	wall = 4,
	gym = 1,
	hatch = 1,
	runner = 1,
	trophies = 2,
	guns = 1,
	gear = 2,
}
rooms.shown = { "old_watch", "silver_coin", "foreman_watch", "gold_chain" }
rooms.guns = { found("ar556_sentry"), found("vk74_stray") }
rooms.stands =
	{ { helmet = found("helmet_anvil"), rig = found("rig_recce"), backpack = found("pack_patrol") } }
rooms.work = { stash = 5000, generator = -1 }
rooms.jobs = { workbench = { recipe = "frag", ready = 2400 }, medical = { recipe = "bandages", ready = 0 } }
rooms.power = { on = true, left = 51000, at = 0 }
rooms.made = { water = 2.4 }
for id, count in { bolts_box = 2, capacitors = 1, copper_wire = 2, fuel_canister = 1, soldering_iron = 1 } do
	for _ = 1, count do
		Inventory.add(stash, found(id))
	end
end
Inventory.add(stash, found("marks", 240000))
-- Behind these stand pictures of the place itself, if there are any in <folder>:
-- tools/map/hideout.luau and render.py draw them.
local ROOMS = {
	"stash",
	"workbench",
	"generator",
	"kitchen",
	"gym",
	"runner",
	"hatch",
	"trophies",
	"guns",
	"gear",
	"intel",
}
local function hideout(name: string, picture: string, more: { [string]: any })
	local view: any = {
		notes = screen.notes,
		width = width,
		height = height,
		now = 0,
		state = rooms,
		stash = stash,
		person = person,
		who = {
			skills = {},
			trust = function()
				return 2
			end,
		},
		news = {},
	}
	for key, value in more do
		view[key] = value
	end
	if more.room then
		-- What the traders sell of what is missing, as the game's page asks it.
		local Errand = harness.shared("Traders/Errand")
		local home = harness.shared("Hideout")
		local account =
			{ stash = stash, traders = {}, progress = { xp = 30000, skills = {}, quests = {}, done = {} } }
		local now = os.time()
		view.errands = {}
		local step = home.next(view.state, more.room)
		if step then
			view.errands[`room/{more.room}`] = Errand.plan(account, step.goods, now)
		end
		for _, recipe in home.recipes do
			if recipe.room == more.room then
				view.errands[`make/{recipe.id}`] = Errand.plan(account, recipe.needs, now)
			end
		end
	end
	save(name, HideoutLayout.solve(view), `#000 url({picture}.png) center/100% 100%`)
end
-- Where the game's camera of Hideout/Place sees them from above.
local above = harness.CFrame.lookAt(View.EYE, View.AT)
local spots = {}
for _, spot in Place.spots do
	local x, z = Place.at(spot, 0, 1.5)
	local at = above:PointToObjectSpace(Vector3.new(x, spot.y, z))
	local k = height / 2 / math.tan(math.rad(View.FIELD / 2)) / -at.Z
	spots[spot.id] = { x = width / 2 + at.X * k, y = height / 2 - at.Y * k }
end
hideout("hideout-above", "above", { spots = spots })
hideout("hideout-walk", "walk", { walking = true, near = "workbench" })
-- Rooms with some of their things missing: what traders sell of them, and who.
for room, level in { workbench = 1, kitchen = 0, light = 1 } do
	local early = table.clone(rooms)
	early.rooms = table.clone(rooms.rooms)
	early.rooms[room], early.jobs = if level > 0 then level else nil, {}
	hideout(`hideout-buy-{room}`, "workbench", { room = room, state = early })
end
do
	-- What the kitchen still lacks is in the backpack.
	local home, early = harness.shared("Hideout"), table.clone(rooms)
	early.rooms = table.clone(rooms.rooms)
	early.rooms.kitchen, early.jobs = nil, {}
	local carries = harness.shared("Inventory").copy(person)
	carries.grids = { {} }
	for i, need in home.next(early, "kitchen").goods do
		local item = harness.shared("Inventory").new(need.id, `need{i}`)
		item.count = need.count
		table.insert(carries.grids[1], { item = item, x = i, y = 0 })
	end
	hideout("hideout-carried", "workbench", { room = "kitchen", state = early, person = carries })
end
for _, room in ROOMS do
	hideout(`hideout-{room}`, room, { room = room })
end

save("intro", Intro.solve(width, height), "#000 url(back-intro.png) center/100% 100%")
local settings =
	Settings.clean({ mouse = 0.7, world = 0.8, hints = 4, keys = { interact = "X", check = "F" } })
for _, tab in SettingsLayout.TABS do
	save(
		`settings-{tab.id}`,
		SettingsLayout.solve({
			width = width,
			height = height,
			settings = settings,
			tab = tab.id,
			level = 3,
			frames = 60,
			waiting = if tab.id == "keys" then "melee" else nil,
			marks = 184500,
		}),
		"#000 url(back-empty.png) center/100% 100%"
	)
end
for i, quit in { {}, { sure = true }, { practice = true } } do
	save(
		`settings-raid-{i}`,
		SettingsLayout.solve({
			width = width,
			height = height,
			settings = settings,
			tab = if i == 3 then "keys" else "game",
			raid = true,
			quit = quit :: any,
		}),
		GAME
	)
end
-- A German keyboard, and somebody who swapped two keys.
Keys.read(function(key)
	local own = { Y = "z", Z = "y", Comma = "," }
	return own[key] or if #key == 1 then string.lower(key) else ""
end)
save(
	"settings-german",
	SettingsLayout.solve({
		width = width,
		height = height,
		settings = settings,
		tab = "keys",
		notice = "Magazine is on F now",
		marks = 184500,
	}),
	"#000 url(back-empty.png) center/100% 100%"
)
Keys.read(function()
	return ""
end)
-- With a controller.
local Look, Pad = harness.shared("Menu/Look"), harness.shared("Pad")
save(
	"settings-pad",
	SettingsLayout.solve({
		width = width,
		height = height,
		settings = Settings.clean(nil),
		tab = "keys",
		pad = true,
		marks = 184500,
	}),
	"#000 url(back-empty.png) center/100% 100%"
)
local keys = Look.named
Look.named = function(text: string): string
	return Keys.show(
		{},
		text,
		setmetatable({}, {
			__index = function(_, id)
				return Pad.label(id)
			end,
		})
	)
end
hud("pad-waiting", {
	phase = "waiting",
	here = 11,
	outlook = 1,
	mates = { { name = "ErenYfy", here = true }, { name = "Mika", here = true } },
}, "#000 url(outlook.png) center/cover")
save(
	"pad-list",
	CalloutLayout.choose(
		{ "Field medkit", "Bandage", "Tourniquet", "Painkillers", "Water bottle", "Frag grenade" },
		2,
		height
	),
	"#000 url(street.png) center/cover"
)
for name, more in
	{
		day = {},
		aim = { aim = 1 },
		night = { dark = 1 - HudLayout.NIGHT },
	}
do
	local view: any = {
		width = width,
		height = height,
		fov = 70,
		now = 4,
		mates = {
			{ name = "Mika", at = Vector3.new(-9, 1, -26) },
			{ name = "Jonas", at = Vector3.new(5, 1.5, -150) },
			{ name = "Lena", at = Vector3.new(-62, 6, -160) },
		},
		calls = {
			{ name = "Lena", at = Vector3.new(16, 6, -120), call = { kind = "enemy", who = 2, at = 1 } },
			{ at = Vector3.new(-38, -6, -90), call = { kind = "loot", who = 1, at = 1 } },
			{ name = "Jonas", at = Vector3.new(30, 2, 20), call = { kind = "help", who = 3, at = 1 } },
		},
	}
	for key, value in more :: any do
		view[key] = value
	end
	save(
		`mates-{name}`,
		MateLayout.solve(view),
		if name == "night" then "linear-gradient(rgba(3,5,9,.9),rgba(3,5,9,.9)), " .. GAME else GAME
	)
end
Look.named = keys
save("compass", Compass.solve({ width = width, look = 38, squad = { 50, 200 } }), GAME)
save(
	"callouts",
	CalloutLayout.solve(1, height, {
		{ who = "Someone, NE", text = "Friendly, don't shoot", at = 0 },
		{ who = "Mika", text = "Cover me", at = 0 },
	}),
	GAME
)
