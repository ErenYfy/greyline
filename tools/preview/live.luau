--!strict
-- The lobby as somebody really finds it: the real client on the real server code is
-- played, and every page drawn without Studio. lune run tools/preview/live <folder>
-- [width] [height] [folder with icons] [actions: "go stash", "step ready" ...]. Each
-- action is pressed in turn and then drawn. With RICH=1 they have played for a while.
local fs = require("@lune/fs")
local process = require("@lune/process")
local draw = require("./sheet")
local harness = require("../../tests/harness")
local Player = require("../../tests/player")
local Server = require("../../tests/server")

local folder = process.args[1]
local width, height = tonumber(process.args[2]) or 1920, tonumber(process.args[3]) or 1080
local icons = process.args[4]

local world = Server.new()
world.boot({}, "hideout")
local player = world.join(1)
world.pass(0.5)
local me = Player.new(world, player, width, height)
local Looks = harness.shared("Wear/Looks")
world.ask(player, "Soldier", "Karl Brandt", Looks.write(Looks.DEFAULT))
world.pass(0.5)
me.pass(0.5)

if process.env.RICH then
	local Deals = harness.shared("Traders/Deals")
	local Goods = harness.shared("Traders")
	local Inventory = harness.shared("Inventory")
	local data = world.saved.player_1
	local uids = 0
	local function uid(): string
		uids += 1
		return `rich{uids}`
	end
	Deals.receive(data.stash, "marks", 640000, uid)
	Deals.receive(data.stash, "crowns", 14, uid)
	for _, id in { "vk47_bastion", "k45p_thorn", "sr308_warden", "pp9_sable", "cs9_linnet" } do
		if harness.shared("Items").get(id) then
			Inventory.add(data.stash, Goods.make(id, uid))
		end
	end
	for id, count in
		{
			helmet_varrow_hc = 1,
			carrier_strake_op6 = 1,
			daypack = 1,
			mag_ar556_30 = 4,
			ammo_556_fmj = 240,
			ammo_556_ap = 60,
			ammo_9mm_fmj = 120,
			bandage = 5,
			medkit_field = 1,
			duct_tape = 2,
			electric_motor = 1,
			car_battery = 1,
			old_watch = 2,
			wire_spool = 3,
			water_bottle = 2,
			canned_stew = 2,
			optic_holo_box = 1,
			optic_4x_tube = 1,
			case_ammo = 1,
		}
	do
		if harness.shared("Items").get(id) then
			for _ = 1, if count > 20 then 1 else count do
				Deals.receive(data.stash, id, if count > 20 then count else 1, uid)
			end
		end
	end
	for _, placed in data.stash.grids[1] do -- brought out of a raid
		local def = harness.shared("Items").get(placed.item.id)
		placed.item.found = def ~= nil and #def.slots == 0 and placed.item.count == nil or nil
	end
	data.progress.xp = 52000
	data.hideout.rooms = {
		stash = 2,
		generator = 1,
		workbench = 1,
		medical = 1,
		water = 1,
		door = 1,
		light = 1,
		vents = 1,
		kitchen = 1,
	}
	data.hideout.made.water = 2
	world.load("InventoryServer").lobby(player)
	world.load("Progress").send(player)
	world.pass(1)
	world.ask(player, "HideoutAsk", "nothing", "")
	me.pass(1)
end

local function save(name: string)
	local all: { any } = {}
	for _, view in me.visible() do
		for _, element in view.sheet do
			local copy = table.clone(element)
			copy.x += view.at.X
			copy.y += view.at.Y
			table.insert(all, copy)
		end
	end
	fs.writeFile(`{folder}/{name}.html`, draw(all, width, height, "#1c1d1b", icons))
end

local actions = {}
for i = 5, #process.args do
	table.insert(actions, process.args[i])
end
save("0-start")
-- "?" in place of an action prints what could be pressed.
for i, action in actions do
	local name, arg = string.match(action, "^(%S+)%s*(.*)$")
	local found = name == "?"
	if found then
		for _, button in me.buttons() do
			print("   ", button.action.name, button.action.arg, button.text)
		end
		continue
	end
	for _, button in me.buttons() do
		if button.action.name == name and (arg == "" or tostring(button.action.arg) == arg) then
			me.click(button.at)
			found = true
			break
		end
	end
	me.pass(1)
	local file = string.gsub(action, "[^%w]+", "-")
	print(i, action, if found then "" else "NOT THERE")
	save(`{i}-{file}`)
end
if me.said and #me.said > 0 then
	print(me.said)
end
