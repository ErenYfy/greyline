--!strict
-- Draws the hideout page without Studio, from the layout the game uses:
--
--   lune run tools/preview/hideout <folder> <folder with icons> [width] [height]
--
-- Behind it stand <folder>/above.png and <folder>/room.png, from tools/map/hideout.luau.
local fs = require("@lune/fs")
local process = require("@lune/process")
local draw = require("./sheet")
local harness = require("../../tests/harness")
local Hideout = harness.shared("Hideout")
local Inventory = harness.shared("Inventory")
local Layout = harness.shared("Hideout/HideoutLayout")
local Place = harness.shared("Hideout/Place")
local View = harness.shared("Hideout/View")

local folder, icons = process.args[1], process.args[2]
local width, height = tonumber(process.args[3]) or 1920, tonumber(process.args[4]) or 1080
local NOW = 1_800_000_000

local made = 0
local function new(id: string, count: number?): any
	made += 1
	local item = Inventory.new(id, `h{made}`)
	item.count = count or item.count
	return item
end
local stash = new("@stash")
for id, count in
	{
		marks = 184500,
		bolts_box = 6,
		wrench_adjust = 2,
		pliers = 1,
		copper_wire = 2,
		multitool = 1,
		duct_tape = 3,
		electric_motor = 2,
		relay_board = 1,
		gas_analyser = 1,
		pressure_gauge = 2,
		lab_flask = 1,
		fuel_canister = 2,
		soldering_iron = 1,
	}
do
	for _ = 1, if id == "marks" then 1 else count do
		Inventory.add(stash, new(id, if id == "marks" then count else nil))
	end
end
for _, id in { "old_watch", "silver_coin", "gold_chain", "ar556_sentry", "vk47_bastion", "bandage" } do
	Inventory.add(stash, new(id))
end

local function state(share: number): any
	local new = Hideout.new()
	for _, room in Hideout.list do
		new.rooms[room.id] = math.floor(#room.steps * share + 0.5)
	end
	return new
end
local half, full = state(0.5), state(1)
half.power = { on = true, left = 50000, at = NOW }
half.work = { medical = NOW - 5, stash = NOW + 2500 }
half.jobs = {
	workbench = { recipe = "frag", ready = NOW + 2400 },
	kitchen = nil,
	runner = { recipe = "scrap", ready = NOW - 3, took = 9000 },
}
half.made = { water = 1.5, server = 0.2 }
full.power = half.power
full.shown = { "old_watch", "silver_coin" }
full.guns = { new("vk47_bastion"), new("ar556_sentry") }
full.stands = { { backpack = new("daypack"), primary = new("ar556_sentry") } }

local eye = harness.CFrame.lookAt(View.EYE, View.AT)
local spots: { [string]: { x: number, y: number } } = {}
for _, spot in Place.spots do
	if not Place.known(spot.id, half.rooms) then
		continue
	end
	local x, z = Place.at(spot, 0, 1.5)
	local at = eye:PointToObjectSpace(harness.Vector3.new(x, spot.y, z))
	local k = height / 2 / math.tan(math.rad(View.FIELD / 2)) / -at.Z
	spots[spot.id] = { x = width / 2 + at.X * k, y = height / 2 - at.Y * k }
end

local function show(name: string, view: any)
	view.width, view.height, view.now = width, height, NOW
	view.stash, view.person = view.stash or stash, new("@person")
	view.news, view.notes = view.news or {}, { quests = "1 done", hideout = "2 ready" }
	view.who = {
		skills = {},
		trust = function()
			return 2
		end,
	}
	view.state = view.state or half
	local behind = if view.room or view.walking then "room" else "above"
	local page = draw(Layout.solve(view), width, height, `url({behind}.png) center/cover`, icons)
	fs.writeFile(`{folder}/hideout-{name}.html`, page)
end
show("above", { spots = spots, pointed = "intel" })
show("start", { spots = spots, state = Hideout.new() })
do
	local poor = new("@stash")
	Inventory.add(poor, new("marks", 21400))
	Inventory.add(poor, new("bolts_box"))
	show("poor", { spots = spots, state = Hideout.new(), stash = poor })
	show("poor-door", { room = "door", state = Hideout.new(), stash = poor })
	show("poor-water", { room = "water", state = Hideout.new(), stash = poor })
end
show("walk", { walking = true, near = "workbench" })
for _, room in { "workbench", "generator", "stash", "medical", "kitchen", "water" } do
	show(room, { room = room })
end
for _, room in { "workbench", "gym", "runner", "hatch", "trophies", "wall", "gear", "guns" } do
	if Hideout.room(room) then
		show(`full-{room}`, { room = room, state = full, walking = room == "gym" })
	end
end
