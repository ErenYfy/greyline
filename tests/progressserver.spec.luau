--!strict
-- Experience and quests on real servers with fake players.
local harness = require("./harness")
harness.shared("Features").quests = true -- how they work once the story is there
local instances = require("./instances")
local Server = require("./server")
local Here = harness.shared("Map/Here")
local Inventory = harness.shared("Inventory")
local Levels = harness.shared("Progress/Levels")
local Mastery = harness.shared("Progress/Mastery")
local Quests = harness.shared("Progress/Quests")
local Spots = harness.shared("Progress/Spots")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local RANGE = { build = function() end, hit = function() end }
local EXIT, SPOT = Vector3.new(800, 5, 0), Vector3.new(300, 5, 0)

local function marker(world: any, tag: string, at: any, id: string?)
	local part = instances.new("Part", tag, world.workspace)
	part.CFrame, part.Position, part.Size = CFrame.new(at), at, Vector3.new(20, 14, 20)
	part:AddTag(tag)
	if id then
		part:SetAttribute("Id", id)
	end
end

-- The map as it was, for the specs after this one.
local function away()
	Here.set(function()
		return nil
	end)
end

local function raid(chart: string?): (any, any)
	local world = Server.new()
	world.workspace:SetAttribute("Chart", chart)
	Here.follow(world.workspace)
	marker(world, "PlayerSpawn", Vector3.new(0, 0, -700))
	marker(world, "Extract", EXIT, "rail_tunnel")
	marker(world, "QuestSpot", SPOT, "garden_hut")
	world.boot({ Range = RANGE })
	local player = world.join(1)
	world.pass(0.5)
	return world, player
end

local function lobby(): (any, any)
	local world = Server.new()
	world.boot({}, "hideout")
	local player = world.join(1)
	world.pass(0.5)
	return world, player
end

local function stand(world: any, player: any, at: any)
	player.Character:PivotTo(CFrame.new(at))
	world.load("Characters").moved(player, at)
end

local function progressOf(world: any, id: number): any
	return world.saved[`player_{id}`].progress
end

local function enemy(world: any, kind: string): any
	local model = instances.character(world.workspace)
	model:SetAttribute("Enemy", kind)
	world.load("Health").add(model)
	return model
end

local function shoot(world: any, by: any, model: any, zone: string)
	world
		.load("Health")
		.damage(model, zone, { damage = 500, penetration = 90, armorDamage = 1, by = by.Character })
end

local function news(world: any, player: any): string
	local last = world.last(player, "ProgressNews")
	return if last then last[1] else ""
end

return {
	["kills count at once, and dying doesn't undo them"] = function()
		local world, player = raid()
		local progress = progressOf(world, 1)
		Quests.take(progress, "qm_first", 0)
		shoot(world, player, enemy(world, "drifter"), "head")
		assert(progress.xp == Levels.kill("drifter", true))
		assert(progress.quests.qm_first.counts[1] == 1)
		assert(string.find(news(world, player), "1/3"))
		shoot(world, player, enemy(world, "foreman"), "thorax")
		player.humanoid.Health = 0
		world.pass(1)
		assert(progress.quests.qm_first.counts[1] == 2)
		assert(progress.xp == Levels.kill("drifter", true) + Levels.kill("foreman", false))
		assert(world.last(player, "ProgressState")[1].xp == progress.xp)
	end,
	["another player is worth more, your own squad nothing"] = function()
		local world, player = raid()
		local other = world.join(2)
		world.pass(0.5)
		local flow = world.load("RaidFlow")
		local same = flow.sameSquad
		flow.sameSquad = function()
			return true
		end
		shoot(world, player, other.Character, "head")
		assert(progressOf(world, 1).xp == 0)
		flow.sameSquad = same
		local third = world.join(3)
		world.pass(0.5)
		shoot(world, player, third.Character, "head")
		assert(progressOf(world, 1).xp == Levels.kill("player", true))
	end,
	["getting out counts, and a new level is announced"] = function()
		local world, player = raid()
		local progress = progressOf(world, 1)
		progress.quests.qm_return = { counts = { 0 } }
		progress.xp = Levels.start(2) - 1
		local found = Inventory.new("bh9_cicada", "brought")
		found.found = true
		assert(Inventory.stow(world.load("InventoryServer").person(player), found) == nil)
		stand(world, player, EXIT)
		world.pass(9)
		assert(world.last(player, "RaidResult")[1].outcome == "extracted")
		assert(progress.quests.qm_return.counts[1] == 1)
		local things = progress.record.last[1].things
		assert(things and things[1].id == "bh9_cicada", "what they brought lies in the hideout")
		local said = {}
		for _, message in world.sent do
			if message.name == "ProgressNews" then
				said[message.args[1]] = true
			end
		end
		assert(said["Level 2"])
	end,
	["dying gives nothing for getting out"] = function()
		local world, player = raid()
		stand(world, player, EXIT)
		world.pass(3)
		player.humanoid.Health = 0
		world.pass(8)
		assert(progressOf(world, 1).xp == 0)
	end,
	["leaving something for a quest takes time and both hands"] = function()
		local world, player = raid()
		local progress = progressOf(world, 1)
		progress.quests.ilse_shop = { counts = { 0, 0 } }
		local person = world.load("InventoryServer").person(player)
		person.parts, person.grids = {}, nil -- also without the first-aid kit everybody starts with
		local kit = Inventory.new("medkit_pocket", "kit")
		person.parts.backpack = Inventory.new("@crate", "bag")
		assert(Inventory.add(person.parts.backpack, kit) == nil)

		world.ask(player, "QuestPlace", "garden_hut") -- from far away
		assert(world.last(player, "QuestPlace") == nil)
		stand(world, player, SPOT)
		world.pass(1)
		world.ask(player, "QuestPlace", "line_hut") -- not this one
		assert(world.last(player, "QuestPlace") == nil)
		world.ask(player, "QuestPlace", "garden_hut")
		assert(world.last(player, "QuestPlace")[1] and player.Character:GetAttribute("HandsBusy") == "quest")
		world.pass(1)
		world.ask(player, "QuestPlace", nil) -- thought better of it
		assert(player.Character:GetAttribute("HandsBusy") == nil)
		world.pass(Spots.TIME)
		assert(progress.quests.ilse_shop.counts[1] == 0 and Inventory.contains(person, "kit"))

		world.ask(player, "QuestPlace", "garden_hut")
		world.pass(2)
		stand(world, player, SPOT + Vector3.new(5, 0, 0)) -- walking off
		world.pass(Spots.TIME)
		assert(Inventory.contains(person, "kit") and player.Character:GetAttribute("HandsBusy") == nil)

		stand(world, player, SPOT)
		world.pass(1)
		world.ask(player, "QuestPlace", "garden_hut")
		world.pass(Spots.TIME + 1)
		assert(progress.quests.ilse_shop.counts[1] == 1 and not Inventory.contains(person, "kit"))
		assert(player.Character:GetAttribute("HandsBusy") == nil)
	end,
	["dying while hiding something keeps it on the body"] = function()
		local world, player = raid()
		local progress = progressOf(world, 1)
		progress.quests.ilse_shop = { counts = { 0, 0 } }
		local person = world.load("InventoryServer").person(player)
		person.parts.backpack = Inventory.new("@crate", "bag")
		Inventory.add(person.parts.backpack, Inventory.new("medkit_pocket", "kit"))
		stand(world, player, SPOT)
		world.pass(1)
		world.ask(player, "QuestPlace", "garden_hut")
		world.pass(1)
		player.humanoid.Health = 0
		world.pass(Spots.TIME + 1)
		assert(progress.quests.ilse_shop.counts[1] == 0)
	end,
	["a quest from taking it to the reward"] = function()
		local world, player = lobby()
		local trusted = {}
		world.stubs.QuestDesk.onTrust(function(_, trader, amount)
			table.insert(trusted, `{trader} {amount}`)
		end)
		local saved = world.saved.player_1
		local before = Quests.has(saved.stash, "marks")
		world.ask(player, "ProgressAsk", "take", "ilse_bandages")
		assert(world.last(player, "ProgressState")[1].quests.ilse_bandages)
		world.ask(player, "ProgressAsk", "give", "ilse_bandages")
		assert(news(world, player) == "Nothing in your stash that fits")
		for i, id in { "bandage", "bandage", "bandage", "tourniquet" } do
			local item = Inventory.new(id, `gift{i}`)
			item.found = true
			assert(Inventory.add(saved.stash, item) == nil)
		end
		world.ask(player, "ProgressAsk", "finish", "ilse_bandages")
		assert(news(world, player) == "This quest isn't finished")
		world.pass(1)
		world.ask(player, "ProgressAsk", "give", "ilse_bandages")
		assert(not Inventory.contains(saved.stash, "gift1"))
		world.ask(player, "ProgressAsk", "finish", "ilse_bandages")
		world.ask(player, "ProgressAsk", "finish", "ilse_bandages")
		assert(Quests.done(saved.progress, "ilse_bandages"))
		assert(
			Quests.has(saved.stash, "marks") == before + 12000 and Quests.has(saved.stash, "medkit_car") == 1
		)
		assert(#trusted == 1 and trusted[1] == `ilse {Quests.get("ilse_bandages").reward.trust}`)
		-- What the player sees is the stash as it is saved.
		local shown = nil
		for _, message in world.sent do
			if message.name == "InventoryRoot" and message.args[1] == saved.stash.uid then
				shown = message.args[2]
			end
		end
		assert(shown == saved.stash)
	end,
	["the thing a quest wants is taken once, and counts only outside"] = function()
		for _, way in { "out", "dead" } do
			local world, player = raid("station_street")
			local progress = progressOf(world, 1)
			progress.quests.broker_till = { counts = { 0 } }
			local spot = Spots.get("market").at
			world.ask(player, "QuestTake", "market")
			assert(progress.quests.broker_till.held == nil, "from far away")
			stand(world, player, spot)
			world.pass(1)
			world.ask(player, "QuestTake", "bus_shelter")
			world.pass(1)
			world.ask(player, "QuestTake", "market")
			assert(progress.quests.broker_till.held[1] == 1 and #progress.quests.broker_till.held == 1)
			assert(string.find(news(world, player), "Dagmar"), news(world, player))
			assert(progress.quests.broker_till.counts[1] == 0)
			if way == "out" then
				stand(world, player, EXIT)
				world.pass(9)
			else
				player.humanoid.Health = 0
				world.pass(8)
			end
			assert(progress.quests.broker_till.held == nil)
			assert(progress.quests.broker_till.counts[1] == (if way == "out" then 1 else 0), way)
		end
		away()
	end,
	["a drawer has to be open before something comes out of it"] = function()
		local world, player = raid("station_street")
		local progress = progressOf(world, 1)
		progress.quests.ilse_letter = { counts = { 0 } }
		local open = false
		world.load("Containers").opened = function()
			return open
		end
		stand(world, player, Spots.get("n9_drawers").at)
		world.pass(1)
		world.ask(player, "QuestTake", "n9_drawers")
		assert(progress.quests.ilse_letter.held == nil)
		open = true
		world.pass(1)
		world.ask(player, "QuestTake", "n9_drawers")
		assert(progress.quests.ilse_letter.held ~= nil)
		away()
	end,
	["a kill is told with the gun, the distance and the clothes"] = function()
		local world, player = raid("station_street")
		local progress = progressOf(world, 1)
		progress.quests.qm_far = { counts = { 0 } }
		progress.quests.qm_pump = { counts = { 0 } }
		progress.quests.qm_shift = { counts = { 0, 0 } }
		stand(world, player, Vector3.new(0, 5, 0))
		local shotgun = harness.shared("Guns").get("m12_harrow").name
		for i, at in { Vector3.new(80, 5, 0), Vector3.new(100, 5, 0) } do
			local model = enemy(world, "drifter")
			model:PivotTo(CFrame.new(at))
			world.load("Wear").follow(model, Inventory.new("@person", `miner{i}`), "uniform_miner")
			world.load("Health").damage(model, "head", {
				damage = 500,
				penetration = 90,
				armorDamage = 1,
				by = player.Character,
				weapon = if i == 1 then shotgun else "Something else",
			})
			assert(progress.quests.qm_pump.counts[1] == 1)
			assert(progress.quests.qm_shift.counts[1] == i)
			assert(progress.quests.qm_far.counts[1] == i - 1)
		end
		away()
	end,
	["who has killed enough with a gun is told, and reloads it faster"] = function()
		local world, player = raid()
		local record = progressOf(world, 1).record
		record.guns = nil -- a save from before
		local person = Inventory.new("@person", "someone")
		local rifle = Inventory.new("m12_harrow", "theirs")
		person.parts = { primary = rifle }
		local guns = world.load("GunServer")
		local function time(): number
			guns.hold(player, person, rifle)
			guns.refresh(player)
			return world.last(player, "GunState")[2].skill
		end
		assert(time() == 1)
		for i = 1, Mastery.LEVELS[2].kills do
			world.load("Health").damage(enemy(world, "drifter"), "head", {
				damage = 500,
				penetration = 90,
				armorDamage = 1,
				by = player.Character,
				weapon = harness.shared("Guns").get("m12_harrow").name,
			})
			local told = string.find(news(world, player), "you know it better, level 2", 1, true) ~= nil
			assert(told == (i == Mastery.LEVELS[2].kills), `after {i}`)
		end
		assert(record.guns.m12_harrow == Mastery.LEVELS[2].kills)
		assert(time() == Mastery.LEVELS[2].time)
	end,
	["nonsense from a client changes nothing"] = function()
		local world, player = lobby()
		local other, runner = raid()
		for _, bad in { 0 / 0, 1.5, "x", {}, true, string.rep("a", 500), "day1_1", "week1" } :: { any } do
			for _, name in { "take", "give", "finish", bad } :: { any } do
				world.pass(0.3)
				world.ask(player, "ProgressAsk", name, bad)
				world.ask(player, "ProgressAsk", name, "tinker_order1", bad)
			end
			other.pass(0.6)
			other.ask(runner, "QuestPlace", bad)
			other.pass(0.6)
			other.ask(runner, "QuestTake", bad)
		end
		assert(next(progressOf(world, 1).quests) == nil and progressOf(world, 1).xp == 0)
		assert(other.last(runner, "QuestPlace") == nil)
	end,
}
