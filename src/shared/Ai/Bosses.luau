--!strict
-- Who comes into a raid besides the drifters: each boss with the people around
-- him, where he belongs and how often he is there. How they fight is in Kinds.
local Kinds = require("./Kinds")

export type Party = {
	id: string,
	kinds: { string }, -- the first one leads
	place: string, -- EnemySpawn's attribute Kind; "drifter" is anywhere
	chance: number,
	at: { number }, -- seconds into the raid, earliest and latest
	roams: boolean, -- walks the whole map instead of one area
	built: boolean, -- false until the map has the place; its quests aren't offered yet
	boss: boolean,
	help: { string }?, -- who comes when he calls
}

export type Arrival = { party: Party, at: number }

local START = { 0, 0 }

local list: { Party } = {
	{
		id = "foreman",
		kinds = { "foreman", "guard", "guard", "guard" },
		place = "foreman",
		chance = 0.75,
		at = START,
		roams = false,
		built = true,
		boss = true,
	},
	{
		id = "dispatcher",
		kinds = { "dispatcher", "signalman", "signalman" },
		place = "dispatcher",
		chance = 0.45,
		at = START,
		roams = false,
		built = true,
		boss = true,
		help = { "signalman", "signalman" },
	},
	{
		id = "brandt",
		kinds = { "nils", "arvid" },
		place = "brandt",
		chance = 0.45,
		at = START,
		roams = false,
		built = true,
		boss = true,
	},
	{
		id = "ferryman",
		kinds = { "ferryman", "deckhand", "deckhand" },
		place = "ferryman",
		chance = 0.45,
		at = START,
		roams = false,
		built = true,
		boss = true,
	},
	{
		id = "undertaker",
		kinds = { "undertaker" },
		place = "drifter",
		chance = 0.35,
		at = { 6 * 60, 12 * 60 },
		roams = true,
		built = true,
		boss = true,
	},
	{
		id = "cordon",
		kinds = { "cordon", "cordon", "cordon", "cordon" },
		place = "drifter",
		chance = 0.4,
		at = { 9 * 60, 17 * 60 },
		roams = true,
		built = true,
		boss = false,
	},
	{
		id = "moles",
		kinds = { "mole", "mole" },
		place = "mole", -- a cellar or a way down into the old mine
		chance = 0.3,
		at = { 4 * 60, 12 * 60 },
		roams = true,
		built = false,
		boss = false,
	},
}

local Bosses = {}

Bosses.MOST = 3 -- bosses in one raid
-- In the new town: one boss at most, and how much rarer each boss and everybody else is.
Bosses.SMALL = { most = 1, chance = 0.55, others = 0.85 }
Bosses.LOOKOUT = 0.55 -- how often someone sits in a place made for it
Bosses.LOOKOUTS = 3
Bosses.CUTTER = 0.14 -- how often a drifter has only a blade

Bosses.list = list

function Bosses.get(id: string): Party?
	for _, party in list do
		if party.id == id then
			return party
		end
	end
	return nil
end

-- The party someone of this kind belongs to.
function Bosses.of(kind: string): Party?
	for _, party in list do
		if table.find(party.kinds, kind) then
			return party
		end
	end
	return nil
end

-- Whether this kind of enemy can be met at all on the map as it is now.
function Bosses.there(kind: string): boolean
	local party = Bosses.of(kind)
	return party == nil or party.built
end

-- Who comes into this raid. `has` says whether the map has places of a kind.
function Bosses.roll(has: (place: string) -> boolean, random: () -> number, small: boolean?): { Arrival }
	local most, share, others = Bosses.MOST, 1, 1
	if small then
		most, share, others = Bosses.SMALL.most, Bosses.SMALL.chance, Bosses.SMALL.others
	end
	local coming: { Arrival } = {}
	local bosses = 0
	-- Starts somewhere else each time, so nobody is always the one left out.
	local first = math.floor(random() * #list)
	for i = 1, #list do
		local party = list[(first + i) % #list + 1]
		local chance = party.chance * (if party.boss then share else others)
		if random() < chance and has(party.place) and not (party.boss and bosses >= most) then
			bosses += if party.boss then 1 else 0
			table.insert(coming, { party = party, at = party.at[1] + (party.at[2] - party.at[1]) * random() })
		end
	end
	return coming
end

-- Drifters in a group. Now and then one of them only has a blade.
function Bosses.drifters(size: number, random: () -> number): { string }
	local kinds = table.create(size, "drifter")
	for i = 2, size do
		if random() < Bosses.CUTTER * 1.5 then
			kinds[i] = "cutter"
		end
	end
	if size == 1 and random() < Bosses.CUTTER then
		kinds[1] = "cutter"
	end
	return kinds
end

for _, party in list do
	for _, id in party.kinds do
		Kinds.get(id)
	end
end

return Bosses
