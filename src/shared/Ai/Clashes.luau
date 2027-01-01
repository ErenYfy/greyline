--!strict
-- Now and then a patrol of the cordon runs into people who are already there, and
-- everybody in the raid hears it. Here is when, who is found, and how long they
-- look for each other. The two fight like anybody else (Mind), nothing is staged.
local Clashes = {}

export type Clash = { at: number, size: number } -- seconds into the raid, soldiers
export type Group = { at: Vector3, size: number }

Clashes.APART = 120 -- seconds to anything else that happens in the raid
Clashes.WAITS = 150 -- seconds it waits for a good moment, then it doesn't happen
Clashes.SEEKS = 120 -- seconds the patrol keeps going to where they are
Clashes.STAYS = 40 -- seconds they look around and search the dead
Clashes.HOME, Clashes.LONG = 30, 300 -- studs from home, or seconds on the way, and they are gone
Clashes.NEAR, Clashes.FAR = 120, 330 -- studs to the nearest player: heard by him, not in his lap
Clashes.FROM, Clashes.TO = 80, 170 -- studs the patrol comes from
Clashes.FETCHES = 260 -- studs the last one left goes to get others

local WHEN = {
	{ chance = 0.6, from = 5 * 60, to = 11 * 60 },
	{ chance = 0.3, from = 15 * 60, to = 24 * 60 },
}
local THREE = 0.4 -- how often they are three instead of two

function Clashes.plan(random: () -> number): { Clash }
	local all = {}
	for _, one in WHEN do
		if random() < one.chance then
			table.insert(all, {
				at = one.from + (one.to - one.from) * random(),
				size = if random() < THREE then 3 else 2,
			})
		end
	end
	return all
end

local function nearest(at: Vector3, players: { Vector3 }): number
	local best = math.huge
	for _, player in players do
		best = math.min(best, (player - at).Magnitude)
	end
	return best
end

-- Which of the groups they find: rather more than they are, far enough from every
-- player and still close enough to one to be heard. Nil when there is none now.
function Clashes.pick(groups: { Group }, players: { Vector3 }, size: number, random: () -> number): number?
	local best, least = nil, math.huge
	for i, group in groups do
		local away = nearest(group.at, players)
		if away < Clashes.NEAR or away > Clashes.FAR then
			continue
		end
		local score = math.max(0, size + 1 - group.size) + random()
		if score < least then
			best, least = i, score
		end
	end
	return best
end

-- Whether a patrol may come from here to people at `to`.
function Clashes.from(at: Vector3, to: Vector3): boolean
	local away = (at - to).Magnitude
	return away >= Clashes.FROM and away <= Clashes.TO
end

return Clashes
