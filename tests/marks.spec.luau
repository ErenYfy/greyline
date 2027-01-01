--!strict
-- What the new town lacks and the game lays itself: starts, enemies, ways out.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Bosses = harness.shared("Ai/Bosses")
local Extracts = harness.shared("Raid/Extracts")
local HudLayout = harness.shared("Raid/HudLayout")
local Here = harness.shared("Map/Here")
local Marks = harness.shared("Map/Marks")
local Leave = harness.shared("View/Leave")
local Ride = harness.shared("View/Ride")
local Supply = harness.shared("Raid/Supply")
local Waves = harness.shared("Ai/Waves")
local Zones = harness.shared("Progress/Zones")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local TOWN = "station_street,miners_flats,station"
local FLATS = CFrame.new(290, -15, 0)

local function on(places: string?)
	Here.set(function(name)
		if name == "Places" then
			return places
		end
		return if places and name == "At_miners_flats" then FLATS else nil
	end)
end

local function tagged(world: any, tag: string): { any }
	local found = {}
	for _, thing in world.workspace:GetDescendants() do
		if thing:HasTag(tag) then
			table.insert(found, thing)
		end
	end
	return found
end

local function town(before: ((world: any) -> ())?): any
	local world = Server.new()
	world.workspace:SetAttribute("Places", TOWN)
	world.workspace:SetAttribute("At_miners_flats", FLATS)
	Here.follow(world.workspace)
	if before then
		before(world)
	end
	world.boot({ Range = { build = function() end, hit = function() end } })
	return world
end

return {
	["every boss and his men are met where the quests say"] = function()
		on(TOWN)
		for _, party in Bosses.list do
			for _, kind in party.kinds do
				local home = Zones.home(kind)
				if home == nil then
					continue
				end
				local found = 0
				for _, mark in Marks.now() do
					if mark.attributes.Kind == party.place then
						found += 1
						assert(Zones.holds(home, mark.at), `{kind} starts outside {home.id}`)
					end
				end
				assert(found >= 2, `{kind} has {found} places`)
			end
		end
		on(nil)
	end,
	["enough places for enemies are far from wherever squads start"] = function()
		on(TOWN)
		local starts, zones = {}, {}
		for _, mark in Marks.now() do
			if mark.tag == "PlayerSpawn" then
				table.insert(starts, mark.at)
			end
		end
		for _, start in starts do
			local far = 0
			for _, mark in Marks.now() do
				if mark.tag == "EnemySpawn" and mark.attributes.Kind == nil then
					local free = (mark.at - start).Magnitude >= Waves.SMALL.start
					far += if free then 1 else 0
					zones[mark.attributes.Zone] = zones[mark.attributes.Zone] or free
				end
			end
			assert(far >= 15, `only {far} from {start}`) -- the first ones are about ten
		end
		for zone, free in zones do
			assert(free, zone)
		end
		on(nil)
	end,
	["every area says how many may be there"] = function()
		on(TOWN)
		-- One without a line counts as a test range, with room for 16. Bosses' parties
		-- have a size of their own.
		for _, mark in Marks.now() do
			local zone = mark.tag == "EnemySpawn" and mark.attributes.Kind == nil and mark.attributes.Zone
			assert(not zone or Waves.areas[zone], `{zone} has no line in Waves.areas`)
		end
		on(nil)
	end,
	["a squad of four starts close together, nobody in another, all looking one way"] = function()
		local world = town()
		local groups: { [string]: { any } } = {}
		for _, part in tagged(world, "PlayerSpawn") do
			local name = part:GetAttribute("Group")
			groups[name] = groups[name] or {}
			table.insert(groups[name], part.CFrame)
		end
		for name, places in groups do
			assert(#places == 4, `{name} has {#places}`)
			for i, a in places do
				for j, b in places do
					local apart = (a.Position - b.Position).Magnitude
					assert(i == j or apart > 3 and apart < 9, `{name}: {i} and {j} are {apart} apart`)
					assert(a.LookVector:Dot(b.LookVector) > 0.999, name)
				end
			end
		end
		local west = groups.west[1].LookVector
		assert(west.Z < -0.99, `{west}`) -- a turn of 0
	end,
	["nobody starts at a way out that is free"] = function()
		on(TOWN)
		for _, start in Marks.now() do
			for _, way in if start.tag == "PlayerSpawn" then Marks.now() else {} do
				local def = way.tag == "Extract" and Extracts.get(way.attributes.Id)
				if def and def.pay == nil and def.key == nil and not def.train then
					-- The shed lies behind a fence and a house: 141 studs on foot from the
					-- nearest start, 185 from the one that is 60 away as the crow flies.
					local least = if def.id == "smugglers_tunnel" then 60 else 100
					assert((way.at - start.at).Magnitude > least, `{start.attributes.Group}, {def.id}`)
				end
			end
		end
		on(nil)
	end,
	["the server lays them once, and leaves alone what a map brings"] = function()
		local world = town(function(world)
			local part = instances.new("Part", "Gate", world.workspace)
			part.CFrame, part.Size = CFrame.new(5, 5, 5), Vector3.new(10, 10, 10)
			part:AddTag("Extract")
			part:SetAttribute("Id", "freight_gate")
		end)
		local ids: { [string]: number } = {}
		for _, part in tagged(world, "Extract") do
			local id = part:GetAttribute("Id")
			assert(Extracts.get(id), id)
			ids[id] = (ids[id] or 0) + 1
		end
		assert(
			ids.freight_gate == 1
				and ids.west_line == 1
				and ids.roadblock == 1
				and ids.bus_stop == 1
				and ids.smugglers_tunnel == 1
		)
		assert(#tagged(world, "PlayerSpawn") == 52 and #tagged(world, "EnemySpawn") > 40)
		assert(Marks.where(Vector3.new(16, 1, -32)) == "Railway station")
		assert(Marks.where(Vector3.new(0, 900, 0)) == nil)
		on(nil)
	end,
	["the supply crate has its places, and lands on each before one comes again"] = function()
		local world = town()
		local spots = tagged(world, "SupplySpot")
		assert(#spots == 13, #spots)
		for _, spot in spots do
			for _, mark in Marks.now() do
				local way = mark.tag == "Extract" and mark.attributes.Id ~= "army_train"
				local free = if way then 42 elseif mark.tag == "PlayerSpawn" then 30 else 0
				assert((mark.at - spot.Position).Magnitude >= free, `{spot:GetAttribute("Name")}, {mark.tag}`)
			end
		end
		local player = world.join(1, Vector3.new(0, 3, 0))
		world.pass(1)
		local seen: { [string]: boolean } = {}
		for _ = 1, #spots do
			local land = world.load("Supply").drop()
			local words = world.last(player, "ProgressNews")[1]
			assert(land and not seen[words], words)
			seen[words] = true
			local named = false
			for _, spot in spots do
				named = named
					or spot.Position == land
						and string.find(words, `Supply crate landing {spot:GetAttribute("Name")}, `, 1, true) == 1
						and #words <= HudLayout.LINE
			end
			assert(named, words)
		end
		assert(world.load("Supply").drop(), "and then from the start")
		-- A flare burns beside it, for those who come at night.
		world.pass(Supply.FALL + 1)
		local lit = 0
		for _, part in tagged(world, "Lit") do
			lit += if part:GetAttribute("Kind") == "light_flare" then 1 else 0
		end
		assert(lit == #spots + 1, lit)
		on(nil)
	end,
	["a key found in the new town fits something there"] = function()
		local world = town(function(world)
			local point = instances.new("Part", "Door", world.workspace)
			point:AddTag("DoorPoint")
			point:SetAttribute("Key", "key_n9_workroom")
		end)
		local rolls = harness.shared("Inventory/LootRoll")
		local function keys(): { [string]: boolean }
			local found: { [string]: boolean } = {}
			for _, place in rolls.places do
				for id in rolls.chances(place) do
					if string.sub(id, 1, 4) == "key_" then
						found[id] = true
					end
				end
			end
			return found
		end
		local here, count = keys(), 0
		for _ in here do
			count += 1
		end
		assert(here.key_n9_workroom and here.key_freight_gate and count == 2, count)
		rolls.keys(nil)
		assert(keys().key_factory_lab)
		on(nil)
	end,
	["the bus has a road, and the others a walk out"] = function()
		local ways: { [string]: any } = {}
		for _, part in tagged(town(), "Extract") do
			ways[part:GetAttribute("Id")] = part
		end
		local stop = ways.bus_stop
		local road = Ride.road(Ride.read(stop:GetAttribute("RideWay")))
		local stood = road.points[#road.points]
		assert(#road.points > 9 and road.length > 100, "a short road")
		assert((stood - stop.Position).Magnitude < 25, "it stops somewhere else")
		-- Seen from outside the gate: in front of the camera, and never through it.
		local eye = stop:GetAttribute("RideEye")
		for i = 0, 40 do
			local away = Ride.away(i / 40 * Ride.LEAVE)
			local bus = Ride.stand(road, road.length - away, true)
			assert((bus.Position - eye).Magnitude > 9, "ran over")
			if away < (eye - stood).Magnitude - Ride.CLOSE then
				assert(Ride.watch(road, eye, away):PointToObjectSpace(bus.Position).Z < 0)
			end
		end
		for _, id in { "west_line", "roadblock", "freight_gate", "smugglers_tunnel" } do
			local part = ways[id]
			local points = Ride.read(part:GetAttribute("WalkWay"))
			local half = part.Size / 2
			local off = part.CFrame:PointToObjectSpace(points[1])
			assert(math.abs(off.X) < half.X + 4 and math.abs(off.Z) < half.Z + 4, `{id} starts elsewhere`)
			-- From every corner of it there is enough way for the whole walk.
			for _, x in { -1, 1 } do
				for _, z in { -1, 1 } do
					local feet = part.CFrame * Vector3.new(half.X * x, 0, half.Z * z)
					local way = Leave.way(Vector3.new(feet.X, points[1].Y, feet.Z), points)
					assert(way.length >= Leave.walked(Leave.WALK), `{id}: {way.length}`)
				end
			end
		end
		on(nil)
	end,
	["the old town gets none of it"] = function()
		on(nil)
		assert(#Marks.now() == 0 and not Marks.small())
	end,
}
