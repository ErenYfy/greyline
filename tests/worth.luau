--!strict
-- Whole raids through the town as it really stands: where everybody starts, how
-- far it is on foot, what lies where, who guards it and which way they leave. All
-- groups of a raid search the same town, so what one took the next doesn't find.
-- How people choose, how often they meet and who wins are guesses.
-- tools/worth.luau prints it. The town comes from greyline-pack, loot-test/tools/ways.py.
local harness = require("./harness")
local street = require("./street")
local Bosses = harness.shared("Ai/Bosses")
local Items = harness.shared("Items")
local Inventory = harness.shared("Inventory")
local LootRoll = harness.shared("Inventory/LootRoll")
local Waves = harness.shared("Ai/Waves")
local Vector3 = require("@lune/roblox").Vector3

local worth = {}

export type Spot = { kind: string, at: { number }, space: { number }?, room: string }
export type Foe = { zone: string, kind: string?, danger: number, far: { number } }
export type Town = {
	spots: { Spot },
	between: { { number } },
	starts: { { id: string, at: { number }, to: { number }, out: { number } } },
	ends: { { id: string, at: { number } } },
	out: { { number } },
	foes: { Foe },
}
export type Find = { id: string, count: number, worth: number, cells: number, kilos: number, gun: boolean }
type Lot = { time: number, finds: { Find } }

local ROLLS = 500 -- how often each spot is filled beforehand
local PACE = { day = 10, night = 8 } -- studs a second, listening at the corners
local LISTENS = 4 -- seconds at each spot for looking round
local SLOWER = 1.2 -- searching by the light of a lamp
local FEEL = { day = 150, night = 330 } -- seconds near a group until it notices somebody
local BY = 70 -- studs on foot that count as near
local MEET = { day = 0.5, night = 0.3 } -- how often two groups of players that near notice each other
local FIGHT = 0.6 -- and shoot
local AGAIN = 150 -- seconds until the same two can meet again
-- How often somebody alone, or three together, beat one, two or three drifters; in
-- a bad place it is less. (tests/fights, measured with whole fights)
local BEATS = { { 0.97, 0.88, 0.75 }, { 0.995, 0.98, 0.94 } }
local HEAVIEST = 28
local FREE = { west_line = true, bus_stop = true } -- ways out that ask for nothing

-- Behind a locked door: how often somebody gets in.
worth.LOCKED = {
	["number 9, workroom"] = 0.2,
	["shut in, front"] = 0.2,
	["shut in, back"] = 0.2,
	["shut in, bath"] = 0.2,
	["wages room"] = 0.5, -- once the power is back
} :: { [string]: number }

local function light(item: any): Find
	local def = Items.get(item.id)
	return {
		id = item.id,
		count = item.count or 1,
		worth = street.worth(item),
		cells = def.size.w * def.size.h,
		kilos = Inventory.weight(item),
		gun = def.gun ~= nil,
	}
end

-- What each spot may hold, rolled beforehand; the same kinds share their lots.
function worth.stock(town: Town, random: () -> number, rolls: number?): ({ { Lot } }, { number }, { number })
	local lots, mean, time = {}, {}, {}
	local known: { [string]: { any } } = {}
	for i, spot in town.spots do
		local space = spot.space
		local key = `{spot.kind} {if space then table.concat(space, " ") else ""}`
		if known[key] == nil then
			local list, total, seconds = {}, 0, 0
			for _ = 1, rolls or ROLLS do
				local lot: Lot = { time = 1.5, finds = {} }
				if space then
					local item =
						LootRoll.at(spot.kind, street.uid, random, Vector3.new(space[1], space[2], space[3]))
					if item then
						table.insert(lot.finds, light(item))
					end
					lot.time = if item then 2 else 0
				else
					local root = street.fill(spot.kind, random)
					lot.time = street.time(spot.kind, root)
					for _, item in street.things(root) do
						table.insert(lot.finds, light(item))
					end
				end
				for _, find in lot.finds do
					total += find.worth
				end
				seconds += lot.time
				table.insert(list, lot)
			end
			known[key] = { list, total / #list, seconds / #list }
		end
		lots[i], mean[i], time[i] = known[key][1], known[key][2], known[key][3]
	end
	return lots, mean, time
end

export type Way = {
	minutes: number, -- when they want to be out
	knows: number, -- 0 takes what is nearest, 1 goes where it is worth it
	most: number?, -- spots each searches
	only: ((spot: Spot) -> boolean)?,
	fights: boolean?, -- goes for the boss
}

export type Group = {
	start: string,
	out: string?, -- nil: they died
	why: string?,
	people: number,
	time: number,
	walked: number,
	searched: number,
	finds: { Find },
	taken: { Find },
	worth: number, -- a head
	killed: number,
	from: { [string]: number }, -- worth by room, of what they found
}

local function pack(finds: { Find }, cells: number): ({ Find }, number)
	local sorted = table.clone(finds)
	table.sort(sorted, function(a: Find, b: Find): boolean
		return a.worth / a.cells > b.worth / b.cells
	end)
	local slung: Find? = nil
	for _, find in finds do
		if find.gun and (slung == nil or find.worth > slung.worth) then
			slung = find
		end
	end
	local taken, total, free, kilos = {}, 0, cells, 0
	for _, find in sorted do
		local needs = if find == slung then 0 else find.cells
		if needs <= free and kilos + find.kilos <= HEAVIEST then
			free, kilos, total = free - needs, kilos + find.kilos, total + find.worth
			table.insert(taken, find)
		end
	end
	return taken, total
end

local rooms: { [any]: number } = {}
function worth.room(gear: { [string]: number }): number
	if rooms[gear] == nil then
		local total = 4 - 14 -- as in tests/street
		for id in gear do
			for _, grid in Items.get(id).grids or {} do
				total += grid.w * grid.h
			end
		end
		rooms[gear] = total
	end
	return rooms[gear]
end

-- One raid. `visits` counts, over many raids, who came to each spot.
function worth.raid(
	town: Town,
	stock: { { Lot } },
	mean: { number },
	seconds: { number },
	random: () -> number,
	groups: number,
	people: number,
	night: boolean,
	way: Way | (index: number) -> Way,
	gear: { [string]: number },
	visits: { number }?
): { Group }
	local pace = if night then PACE.night else PACE.day
	local slower = if night then SLOWER else 1
	local near = {} :: { { group: number, at: number, spot: number } }
	-- Who is where: groups of drifters by the place they came from.
	local foes: { { point: number, size: number, kinds: { string }, from: number, dead: boolean, danger: number } } =
		{}
	local zones: { [string]: { number } } = {}
	for i, foe in town.foes do
		if foe.kind == nil then
			zones[foe.zone] = zones[foe.zone] or {}
			table.insert(zones[foe.zone], i)
		end
	end
	local names = {}
	for zone in zones do
		table.insert(names, zone)
	end
	table.sort(names)
	for _, zone in names do
		local crowd, came = Waves.crowd(zone, groups * people), 0
		local at: number? = 0
		while at do
			local size = Waves.size(crowd, at == 0, if at == 0 then 0 else crowd.most - 1, came, 0, 18)
			came += size
			for _, some in Waves.groups(size, random) do
				local point = zones[zone][1 + math.floor(random() * #zones[zone])]
				table.insert(foes, {
					point = point,
					size = some,
					kinds = Bosses.drifters(some, random),
					from = at,
					dead = false,
					danger = town.foes[point].danger,
				})
			end
			at = Waves.again(at, random)
		end
	end
	for _, arrival in
		Bosses.roll(function(kind)
			for _, foe in town.foes do
				if foe.kind == kind then
					return true
				end
			end
			return false
		end, random, true)
	do
		local points = {}
		for i, foe in town.foes do
			if foe.kind == arrival.party.place then
				table.insert(points, i)
			end
		end
		if #points > 0 and arrival.party.boss then
			table.insert(foes, {
				point = points[1 + math.floor(random() * #points)],
				size = 5,
				kinds = arrival.party.kinds,
				from = arrival.at,
				dead = false,
				danger = 0.8,
			})
		end
	end

	local left: { [number]: boolean } = {}
	for i in town.spots do
		left[i] = true
	end
	for room, chance in worth.LOCKED do
		if random() >= chance then
			for i, spot in town.spots do
				if spot.room == room then
					left[i] = nil
				end
			end
		end
	end

	local order = {}
	for i = 1, #town.starts do
		table.insert(order, i)
	end
	for i = #order, 2, -1 do
		local j = 1 + math.floor(random() * i)
		order[i], order[j] = order[j], order[i]
	end
	local list: { Group } = {}
	local state: { { at: number?, start: number, met: { [number]: number }, over: boolean } } = {}
	for i = 1, groups do
		list[i] = {
			start = town.starts[order[i]].id,
			people = people,
			time = 0,
			walked = 0,
			searched = 0,
			finds = {},
			taken = {},
			worth = 0,
			killed = 0,
			from = {},
		}
		state[i] = { start = order[i], met = {}, over = false }
	end
	local cells = worth.room(gear) * people
	local ways: { Way } = {}
	for i = 1, groups do
		ways[i] = if type(way) == "function" then way(i) else way
	end

	-- The nearest free way out, and how far.
	local function out(i: number): (string, number)
		local far = if state[i].at then town.out[state[i].at :: number] else town.starts[state[i].start].out
		local best, id = math.huge, ""
		for k, exit in town.ends do
			if FREE[exit.id] and far[k] >= 0 and far[k] < best then
				best, id = far[k], exit.id
			end
		end
		return id, best
	end
	local function dies(i: number, why: string)
		list[i].why, state[i].over = why, true
	end
	-- Stays `long` seconds about a spot.
	local function risk(i: number, spot: number, long: number)
		local group = list[i]
		for _, foe in foes do
			if foe.dead or foe.from > group.time then
				continue
			end
			local far = town.foes[foe.point].far[spot]
			if far < 0 or far > BY then
				continue
			end
			local feel = (if night then FEEL.night else FEEL.day) * (0.5 + far / BY)
			if random() < 1 - math.exp(-long / feel) then
				local odds = BEATS[if people == 1 then 1 else 2]
				local win = odds[math.min(foe.size, 3)]
					- math.max(0, foe.danger - 0.3) * (if people == 1 then 0.2 else 0.06)
				if foe.size > 3 then
					win = if people == 1 then 0.25 else 0.6
				end
				if random() >= win then
					dies(i, if foe.size > 3 then "boss" else "drifters")
					return
				end
				foe.dead = true
				group.killed += foe.size
				for _, kind in foe.kinds do
					local things, time = street.body(kind, foe.danger, random)
					group.time += time / people
					for _, item in things do
						local find = light(item)
						table.insert(group.finds, find)
						group.from.bodies = (group.from.bodies or 0) + find.worth
					end
				end
			end
		end
		for _, other in near do
			local them = state[other.group]
			if other.group == i or them.over or math.abs(other.at - group.time) > 40 then
				continue
			end
			local far = town.between[spot][other.spot]
			if far > BY or (state[i].met[other.group] or -1e9) > group.time - AGAIN then
				continue
			end
			state[i].met[other.group], them.met[i] = group.time, group.time
			if random() < (if night then MEET.night else MEET.day) * FIGHT then
				local loser, winner = i, other.group
				if random() < 0.5 then
					loser, winner = winner, loser
				end
				dies(loser, "players")
				table.move(
					list[loser].finds,
					1,
					#list[loser].finds,
					#list[winner].finds + 1,
					list[winner].finds
				)
				list[winner].time += 25
				if loser == i then
					return
				end
			end
		end
	end

	while true do
		local i = 0
		for k, group in list do
			if not state[k].over and (i == 0 or group.time < list[i].time) then
				i = k
			end
		end
		if i == 0 then
			break
		end
		local group, mine, plan = list[i], state[i], ways[i]
		local exit, far = out(i)
		local best, score, farthest = 0, 0, 0
		if group.searched < (plan.most or math.huge) * people then
			local reach = if mine.at then town.between[mine.at] else town.starts[mine.start].to
			for k in left do
				local d = reach[k]
				if d < 0 or (plan.only and not plan.only(town.spots[k])) then
					continue
				end
				local home = math.huge
				for e, exit in town.ends do
					if town.out[k][e] >= 0 and FREE[exit.id] then
						home = math.min(home, town.out[k][e])
					end
				end
				if group.time + (d + home) / pace + seconds[k] > plan.minutes * 60 then
					continue
				end
				local cost = d / pace + (seconds[k] * slower + LISTENS) / people
				local value = (mean[k] + 1500) ^ plan.knows / cost * (0.6 + 0.8 * random())
				if value > score then
					best, score, farthest = k, value, d
				end
			end
		end
		if best == 0 then
			-- Out, past whoever is there.
			local at = mine.at
			if at then
				local long = far / pace
				for _ = 1, 3 do
					if not mine.over then
						group.time += long / 3
						risk(i, at, math.min(long / 3, 12))
					end
				end
			end
			if not mine.over then
				group.walked += far
				group.time += 7
				group.out, mine.over = exit, true
			end
			continue
		end
		local walk = farthest / pace
		group.walked += farthest
		group.time += walk
		left[best] = nil
		if visits then
			visits[best] += 1
		end
		local lot = stock[best][1 + math.floor(random() * #stock[best])]
		local long = (lot.time * slower + LISTENS) / people
		mine.at = best
		risk(i, best, math.min(walk, 15) + long)
		if mine.over then
			continue
		end
		group.time += long
		group.searched += 1
		table.insert(near, { group = i, at = group.time, spot = best })
		if #near > groups * 6 then
			table.remove(near, 1)
		end
		local room = town.spots[best].room
		for _, find in lot.finds do
			table.insert(group.finds, find)
			group.from[room] = (group.from[room] or 0) + find.worth
		end
	end
	for _, group in list do
		if group.out then
			local total
			group.taken, total = pack(group.finds, cells)
			group.worth = total / people
		end
	end
	return list
end

return worth
