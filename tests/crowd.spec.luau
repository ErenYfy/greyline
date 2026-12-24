--!strict
-- Pretend players let loose on the real servers. For a longer hunt raise
-- PLAYERS and SECONDS and try other seeds.
local arena = require("./arena")
local crowd = require("./crowd")
local harness = require("./harness")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")

local PLAYERS, SECONDS = 8, 15

local function play(seed: number)
	local raid = crowd.new(PLAYERS, seed)
	local world = raid.world
	local ends, checkAt = world.now + SECONDS, 0
	while world.now < ends do
		raid:step()
		if world.now >= checkAt then
			checkAt = world.now + 0.5
			raid:check()
		end
		if raid.random() < 0.01 then
			local id = 1 + math.floor(raid.random() * PLAYERS)
			if raid.players[id] then
				raid:quit(id)
			else
				raid:join(id)
			end
		end
	end
	assert(world.warned == nil, world.warned)
end

return {
	["a raid of cheaters, fights and quitting loses and doubles nothing"] = function()
		play(51)
	end,
	["moving things about in the lobby loses and doubles nothing"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local random = arena.random(7)
		local data = world.load("Saves").data(player)
		for _, slot in { "rig", "backpack" } do
			for _, def in Items.list do
				local place = { holder = data.person.uid, slot = slot }
				if Inventory.put(data.person, Inventory.new(def.id, slot), place) == nil then
					break
				end
			end
		end
		for i = 1, 22 do
			local def = Items.list[math.floor(random() * #Items.list) + 1]
			Inventory.add(data.stash, Inventory.new(def.id, `extra_{i}`))
		end
		local quests = data.progress.quests
		quests.ilse_shop = { counts = { 1, 1 } }

		local function count(): (number, { [string]: string }, { any })
			local rounds, where, list = 0, {}, {}
			for name, root in { person = data.person, stash = data.stash } do
				rounds += crowd.amount(root)
				Inventory.walk(root, function(item)
					assert(where[item.uid] == nil, `{item.id} is in {where[item.uid]} and in {name}`)
					where[item.uid] = name
					table.insert(list, { root = root, item = item })
					return false
				end)
				assert(#Inventory.repair(Inventory.copy(root)) == 0)
			end
			return rounds, where, list
		end
		-- As often from the person as from the much fuller stash.
		local function some(list: { any }, roomy: boolean): any
			local root = if random() < 0.5 then data.person else data.stash
			while true do
				local one = list[1 + math.floor(random() * #list)]
				if one.root == root and (not roomy or one.item.grids) then
					return one
				end
			end
		end
		local before, _, list = count()
		local moved = 0
		for _ = 1, 1000 do
			local a, b = some(list, false), some(list, random() < 0.8)
			local slots = { "rig", "backpack", "primary", "holster", "magazine", "helmet" }
			local holder = if random() < 0.6 then b.root else b.item
			local wide = if holder == data.stash then 10 else 3
			local target: any = { holder = b.item.uid, slot = slots[1 + math.floor(random() * #slots)] }
			if random() < 0.7 then
				target = {
					holder = holder.uid,
					grid = if random() < 0.7 then 1 else 2,
					x = math.floor(random() * wide),
					y = math.floor(random() * wide),
					turned = random() < 0.5,
				}
			end
			local roll, ask = random(), nil
			if roll < 0.2 then
				ask = { "pick", a.root.uid, a.item.uid }
			elseif roll < 0.7 then
				local part = if (a.item.count or 1) > 1 and random() < 0.5
					then math.floor(random() * 20)
					else nil
				ask = { "move", a.root.uid, a.item.uid, b.root.uid, target, part }
			elseif roll < 0.77 then
				ask = { "merge", a.root.uid, a.item.uid, b.root.uid, b.item.uid }
			elseif roll < 0.8 then
				local slots = (Items.get(b.item.id) or {}).partSlots or { "muzzle" }
				local slot = slots[1 + math.floor(random() * #slots)] or "muzzle"
				local part = if random() < 0.6 then a.item.uid else nil
				ask = { "fit", a.root.uid, part, b.root.uid, b.item.uid, slot }
			elseif roll < 0.86 then
				ask = { "load", a.root.uid, a.item.uid, b.item.uid, 30 }
			elseif roll < 0.92 then
				ask = { "unload", a.item.uid }
			else
				ask = { "drop", a.item.uid }
			end
			world.ask(player, "InventoryAsk", table.unpack(ask, 1, 6))
			world.pass(0.1)
			local rounds, where, now = count()
			assert(rounds == before, `{before} rounds and coins became {rounds} after {ask[1]}`)
			for _, old in list do
				local def = Items.get(old.item.id)
				assert(where[old.item.uid] or (def and def.stack > 1), `{old.item.id} is gone after {ask[1]}`)
				if where[old.item.uid] and data[where[old.item.uid]] ~= old.root then
					moved += 1
				end
			end
			list = now
		end
		assert(moved > 20, `only {moved} things moved`)
		crowd.storable(data, "save")
		-- A reward comes once, however often it is asked for.
		for _ = 1, 5 do
			world.ask(player, "ProgressAsk", "finish", "ilse_shop")
			world.pass(0.5)
		end
		local xp = data.progress.xp
		world.ask(player, "ProgressAsk", "finish", "ilse_shop")
		assert(data.progress.xp == xp and xp <= 1800)
	end,
}
