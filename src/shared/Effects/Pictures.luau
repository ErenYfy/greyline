--!strict
-- Every picture an effect uses, drawn by tools/effects/pictures.py. `grid` is
-- how many frames there are along one side. "play" runs through them once,
-- "loop" goes round, and without either each particle keeps one of them.
local Ids = require("./Ids")

export type Picture = { grid: number?, how: ("play" | "loop")?, spare: string? }

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

local Pictures = {}

Pictures.puffs = {
	flash = { grid = 2, spare = FIRE },
	jet = { grid = 2, spare = FIRE },
	glow = { spare = FIRE },
	smoke = { grid = 4, how = "play", spare = SMOKE },
	dust = { grid = 4, how = "play", spare = SMOKE },
	fire = { grid = 4, how = "loop", spare = FIRE },
	spark = { spare = FIRE },
	chips = { grid = 2, spare = SMOKE },
	splinters = { grid = 2, spare = SMOKE },
	shards = { grid = 2, spare = SMOKE },
	mist = { grid = 2, spare = SMOKE },
	drops = { grid = 2, spare = SMOKE },
	ripple = { grid = 4, how = "play" },
	mote = { spare = SMOKE },
} :: { [string]: Picture }

-- Marks left on surfaces, and how many of each there are to pick from.
Pictures.marks = {
	hole_stone = 3,
	hole_brick = 2,
	hole_plaster = 2,
	hole_wood = 3,
	hole_metal = 3,
	hole_soil = 2,
	hole_cloth = 2,
	hole_tile = 2,
	scorch = 2,
	blood_drops = 3,
} :: { [string]: number }

-- Pictures laid over a whole surface that repeat after so many studs.
Pictures.sheets = {
	pane_drops = 3, -- drops standing on a window
	pane_runs = 4, -- drops running down it
	-- Light and shadow of cloth in the hands; the colour comes from below. Across
	-- a strip they fit once, whatever its width.
	cloth_weave = 0.45,
	cloth_web = 0.3,
	cloth_foam = 0.45,
} :: { [string]: number }

-- Every id there is.
function Pictures.all(): { string }
	local list = {}
	for _, id in Ids do
		table.insert(list, id)
	end
	return list
end

-- The id to draw with and whether it's our own picture. Nil when there is none.
function Pictures.puff(name: string): (string?, boolean)
	if Ids[name] then
		return Ids[name], true
	end
	return Pictures.puffs[name].spare, false
end

function Pictures.sheet(name: string): string?
	return Ids[name]
end

-- `pick` is 0 to 1 and chooses one of them.
function Pictures.mark(name: string, pick: number): string?
	return Ids[`{name}_{1 + math.min(math.floor(pick * Pictures.marks[name]), Pictures.marks[name] - 1)}`]
end

return Pictures
