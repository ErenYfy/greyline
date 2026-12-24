--!strict
-- Draws the raid and lobby screens without Studio, from the same layouts the
-- game uses: lune run tools/preview/raid <folder> [width] [height] [folder with icons]
local fs = require("@lune/fs")
local process = require("@lune/process")
local harness = require("../../tests/harness")
local HudLayout = harness.shared("Raid/HudLayout")
local InsuranceLayout = harness.shared("Economy/InsuranceLayout")
local Inventory = harness.shared("Inventory")
local Kit = harness.shared("Inventory/Kit")
local Market = harness.shared("Economy/Market")
local MarketLayout = harness.shared("Economy/MarketLayout")
local LobbyLayout = harness.shared("Raid/LobbyLayout")
local QuestLayout = harness.shared("Progress/QuestLayout")
local UniformLayout = harness.shared("Wear/UniformLayout")
local Vector3 = harness.Vector3

local folder = process.args[1]
local width, height = tonumber(process.args[2]) or 1920, tonumber(process.args[3]) or 1080

local icons = process.args[4] -- <item id>.png, from icon.py

local function css(c: any, fade: number?): string
	return `rgba({c[1]},{c[2]},{c[3]},{1 - (fade or 0)})`
end

local ALIGN = { left = "left", right = "right", middle = "center" }

local function save(name: string, sheet: any, back: string)
	local out = {}
	for _, e in sheet do
		local style =
			`left:{e.x}px;top:{e.y}px;width:{e.w}px;height:{e.h}px;line-height:{e.h}px;text-align:{ALIGN[e.align or "left"]};`
		if e.fill then
			style ..= `background:{css(e.fill, e.fade)};`
		end
		if e.line then
			style ..= `box-shadow:0 0 0 1px {css(e.line)};`
		end
		if e.text then
			style ..= `color:{css(e.colour)};font-size:{e.size * 0.88}px;font-weight:{if e.bold
				then 700
				else 500};`
		end
		local image = ""
		if e.picture and icons and fs.isFile(`{icons}/{e.picture}.png`) then
			image =
				`<img src="file://{icons}/{e.picture}.png" style="position:absolute;inset:3px;width:{e.w - 6}px;height:{e.h - 6}px;object-fit:contain">`
		end
		table.insert(out, `<p style="{style}">{image}{e.text or ""}</p>`)
	end
	fs.writeFile(
		`{folder}/{name}.html`,
		`<!doctype html><meta charset=utf-8><style>body\{margin:0;height:{height}px;overflow:hidden;background:{back}}p\{position:absolute;margin:0;font-family:Montserrat,Arial,sans-serif;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}</style>{table.concat(
			out
		)}`
	)
end

local GAME = "linear-gradient(#8d99a0,#6d7466 55%,#4c4f3f)"

local function hud(name: string, more: { [string]: any })
	local view: any = {
		width = width,
		height = height,
		now = 0,
		phase = "running",
		here = 5,
		expected = 8,
		endsAt = 1724,
		showing = false,
		has = false,
		me = Vector3.new(0, 0, 0),
		quests = {},
		news = {},
		gained = 0,
		level = 7,
		legs = 100,
		arms = 100,
		exits = {
			{ id = "rail_tunnel", position = Vector3.new(960, 0, -240), open = true },
			{ id = "logging_road", position = Vector3.new(-860, 0, -940), open = true },
			{ id = "canal_barge", position = Vector3.new(-350, 0, 780), open = false },
			{ id = "freight_gate", position = Vector3.new(0, 0, -870), open = true },
			{ id = "south_checkpoint", position = Vector3.new(890, 0, 870), open = true },
			{ id = "radio_mast", position = Vector3.new(-830, 0, 0), open = true },
		},
	}
	for key, value in more do
		view[key] = value
	end
	save(name, HudLayout.solve(view), GAME)
end

hud("hud-waiting", { phase = "waiting" })
hud("hud-clock", { showing = true, exit = { id = "rail_tunnel", status = "open", leaveAt = 3.4 } })
hud("hud-quests", {
	legs = 60,
	arms = 20,
	showing = true,
	quests = {
		{ text = "Kill 5 enemies with headshots", count = "2/5" },
		{ text = "Get out through the Canal Barge", count = "0/1" },
		{ text = "Medrow field trauma kit: leave it behind the gas station counter", count = "0/1" },
	},
	news = { "Clean Work  ·  Kill 5 enemies with headshots  ·  2/5", "Level 7" },
	spot = { item = "medkit_field", has = true, doneAt = 2 },
})
hud("hud-pay", { has = true, exit = { id = "south_checkpoint", status = "pay" } })
hud("hud-locked", { exit = { id = "freight_gate", status = "key" } })
hud("hud-pickup", { exit = { id = "radio_mast", status = "coming", changesAt = 42 } })
hud("hud-out", {
	result = {
		outcome = "extracted",
		exit = "Rail Tunnel",
		time = 1312,
		players = 2,
		enemies = 5,
		found = 184300,
		backAt = 12,
	},
	gained = 2130,
})

local lobby: any = {
	me = 1,
	leader = 1,
	squad = {
		{ id = 1, name = "Eren", ready = false, away = false },
		{ id = 2, name = "Mika", ready = true, away = false },
		{ id = 3, name = "Jonas", ready = false, away = true },
	},
	invites = { { id = 4, name = "Tariq" } },
	others = {
		{ id = 5, name = "Lena", asked = true },
		{ id = 6, name = "Sam", asked = false },
		{ id = 7, name = "Old_Wolf_77", asked = false },
	},
}
local screen: any = {
	width = width,
	height = height,
	now = 0,
	loaded = true,
	xp = 9400,
	notes = { quests = "1 done", hideout = "2 ready" },
}
save("lobby-squad", LobbyLayout.solve(lobby, screen), "#000")
lobby.squad = { lobby.squad[1] }
lobby.invites = {}
lobby.drifter = { standing = 1.4, readyAt = 0 }
save("lobby-alone", LobbyLayout.solve(lobby, screen), "#000")
lobby.queue = { leavesAt = 37, players = 6, going = false, late = false }
screen.notice = "Too late to stop"
save("lobby-queue", LobbyLayout.solve(lobby, screen), "#000")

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
local quests: any = { width = width, height = height, unix = 1_798_113_600, progress = progress, news = {} }
for name, more in
	{
		["quests-active"] = { tab = "quartermaster", chosen = "qm_restock" },
		["quests-ready"] = { tab = "quartermaster", news = { "Make room in your stash for the reward" } },
		["quests-new"] = { tab = "ilse" },
		["quests-today"] = { tab = "today" },
		["quests-skills"] = { tab = "skills" },
	} :: { [string]: any }
do
	local view = table.clone(quests)
	for key, value in more do
		view[key] = value
	end
	save(name, QuestLayout.solve(view), "#000")
end
save("uniform", UniformLayout.solve("uniform_combat_multi", width, height), "#000")

local uids = 0
local function newUid(): string
	uids += 1
	return `u{uids}`
end
local person, stash = Inventory.new("@person", newUid()), Inventory.new("@stash", newUid())
Kit.give(person, stash, newUid)
person.parts.primary.insured = 1
local money = Inventory.new("marks", newUid())
money.count = 61500
Inventory.add(stash, money)
local pay = Inventory.new("marks", newUid())
pay.count = 38000
save(
	"insurance",
	InsuranceLayout.solve({
		width = width,
		height = height,
		unix = 0,
		me = 1,
		person = person,
		stash = stash,
		parcels = {
			{ id = "a", from = "market", at = 0, till = 200000, items = { pay } },
			{
				id = "b",
				from = "insurance",
				at = 7800,
				till = 300000,
				items = { Inventory.new("melee_ring7", "x"), Inventory.new("mag_ar556_30", "y") },
			},
		},
		news = {},
	}),
	"#000"
)

local function found(id: string, count: number?): any
	local item = Inventory.new(id, newUid())
	item.count, item.found = count, true
	return item
end
local shelf: { any } = {}
for i, name in
	{ "Lena", "Sam", "Old_Wolf_77", "Mika", "Jonas", "Tariq", "Lena", "Sam", "Mika", "Jonas", "Lena" }
do
	local item = found("ammo_556_fmj", 10 * i)
	Market.put(shelf, { id = `{i}`, seller = i, name = name, price = 900 * i, till = 99999, item = item }, 0)
end
for _, id in { "bandage", "ar556_sentry", "splint_alu", "melee_ring7", "mag_ar556_30" } do
	Inventory.add(stash, found(id))
end
local rows, page, pages = Market.page(shelf, nil, 1, 0)
for _, tab in { "ammo", "sell" } do
	save(
		`market-{tab}`,
		MarketLayout.solve({
			width = width,
			height = height,
			unix = 0,
			me = 4,
			level = 12,
			stash = stash,
			tab = tab,
			rows = rows,
			page = page,
			pages = pages,
			sure = "2",
			mine = { { id = "m", shelf = "food", price = 5200, till = 90000, item = found("melee_ring7") } },
			pick = Market.sellable(stash)[1].uid,
			price = 48000,
			sellPage = 1,
			news = { "Ferrow Ring-7 dagger was sold" },
		}),
		"#000"
	)
end

local Hideout = harness.shared("Hideout")
local HideoutLayout = harness.shared("Hideout/HideoutLayout")
local rooms = Hideout.new()
rooms.rooms = { generator = 1, workbench = 2, medical = 1, water = 1 }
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
for _, room in { "workbench", "generator", "water", "stash", "server" } do
	save(
		`hideout-{room}`,
		HideoutLayout.solve({
			width = width,
			height = height,
			now = 0,
			state = rooms,
			stash = stash,
			room = room,
			news = {},
		}),
		"#000"
	)
end
