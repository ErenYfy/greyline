--!strict
-- The lights and lasers on a gun: which it has, where they sit, and what the
-- switch goes through. A part says so itself, with a point "Light" or "Laser".
local Gunsmith = require("../Gunsmith")
local Items = require("../Items")
local Types = require("./Types")

export type Mode = "off" | "light" | "laser" | "both" | "infrared"
export type Kind = "light" | "laser" | "infrared"
export type Lamp = { kind: Kind, id: string, frame: CFrame } -- in the gun's space, -Z is the beam

type Colour = { number } -- 0 to 255
export type Look = {
	angle: number, -- degrees, the soft light around the beam
	wide: number, -- how bright that is
	hot: number, -- degrees, the bright spot in the middle
	narrow: number, -- how bright that is
	colour: Colour,
}
export type Laser = {
	colour: Colour,
	infrared: boolean?, -- has a second one, with a soft light, that only night vision shows
}

local Lamps = {}

local WHITE, COOL, COLD = { 255, 247, 234 }, { 244, 248, 255 }, { 228, 238, 255 }
local YELLOW = { 255, 224, 166 } -- a bulb, not a diode
local RED, GREEN = { 255, 30, 24 }, { 60, 255, 70 }

-- Each like the real one it is made after: what fills a room, what reaches far,
-- and the old ones with a bulb.
local looks: { [string]: Look } = {
	tac_light = { angle = 60, wide = 1.4, hot = 22, narrow = 3.4, colour = WHITE },
	tac_scout = { angle = 78, wide = 2.1, hot = 26, narrow = 4.2, colour = COOL },
	tac_scout_mini = { angle = 64, wide = 1.5, hot = 20, narrow = 3.8, colour = COOL },
	tac_light_harbor = { angle = 42, wide = 1.2, hot = 11, narrow = 7.5, colour = COOL },
	tac_light_pointer = { angle = 66, wide = 1.5, hot = 24, narrow = 3.2, colour = COLD },
	tac_combo = { angle = 72, wide = 1.7, hot = 22, narrow = 3.8, colour = COOL },
	tac_light_compact = { angle = 72, wide = 1.7, hot = 22, narrow = 3.8, colour = COOL },
	tac_pistol_harbor = { angle = 58, wide = 1.4, hot = 16, narrow = 4.8, colour = COOL },
	tac_pistol_harbor_s = { angle = 84, wide = 1.7, hot = 32, narrow = 2.5, colour = WHITE },
	tac_laser_pistol = { angle = 60, wide = 1.1, hot = 22, narrow = 2.8, colour = WHITE },
	tac_obsidian_light = { angle = 50, wide = 0.9, hot = 18, narrow = 2.4, colour = YELLOW },
	tac_hornet_ring = { angle = 46, wide = 0.9, hot = 16, narrow = 2.9, colour = YELLOW },
	hg_hornet_wide = { angle = 64, wide = 1.5, hot = 20, narrow = 3.8, colour = WHITE },
	hg_m12_light = { angle = 60, wide = 1.4, hot = 18, narrow = 4, colour = WHITE },
}
local USUAL: Look = { angle = 62, wide = 1.6, hot = 22, narrow = 4, colour = WHITE }

local lasers: { [string]: Laser } = {
	tac_laser = { colour = RED, infrared = true },
	tac_laser_ergo = { colour = GREEN, infrared = true },
	tac_laser_combo = { colour = RED, infrared = true },
	tac_laser_slim = { colour = RED, infrared = true },
	tac_laser_pistol = { colour = GREEN, infrared = true },
	tac_laser_pointer = { colour = GREEN },
	tac_combo = { colour = RED },
	tac_wren_laser = { colour = RED },
}
local PLAIN: Laser = { colour = RED }

local ZERO = 180 -- studs where a laser's dot is on the spot the bullet goes

function Lamps.of(item: Items.Item, gun: Types.Gun): { Lamp }
	local found: { Lamp } = {}
	local function add(kind: Kind, id: string, frame: CFrame)
		table.insert(found, { kind = kind, id = id, frame = frame })
	end
	local muzzle = gun.rig.points.Muzzle
	local target = Vector3.new(muzzle.X, muzzle.Y, muzzle.Z - ZERO)
	for _, spot in Gunsmith.spots(item) do
		local part = spot.part
		local points = part and part.points
		if part == nil or points == nil or spot.closed then
			continue
		end
		if points.Light then
			add("light", part.id, CFrame.new(spot.frame * points.Light))
		end
		if points.Laser then
			local frame = CFrame.lookAt(spot.frame * points.Laser, target)
			add("laser", part.id, frame)
			if Lamps.laser(part.id).infrared then
				add("infrared", part.id, frame)
			end
		end
	end
	return found
end

-- What the light of a part looks like.
function Lamps.look(id: unknown): Look
	return if type(id) == "string" then looks[id] or USUAL else USUAL
end

-- Studs its bright spot reaches: a narrow strong one much further than a bulb.
-- 120 is the most Roblox allows.
function Lamps.reach(look: Look): number
	return math.clamp(60 + 25 * (look.narrow - 2.4) * 22 / look.hot, 60, 120)
end

function Lamps.laser(id: unknown): Laser
	return if type(id) == "string" then lasers[id] or PLAIN else PLAIN
end

-- What the switch can be set to, in order. With night vision in front of the
-- eyes the infrared comes first: white light would only blind them.
function Lamps.modes(lamps: { Lamp }, night: boolean?): { Mode }
	local has: { [string]: boolean } = {}
	for _, lamp in lamps do
		has[lamp.kind] = true
	end
	local modes: { Mode } = { "off" }
	if has.infrared and night then
		table.insert(modes, "infrared" :: Mode)
	end
	if has.light then
		table.insert(modes, "light" :: Mode)
	end
	if has.laser then
		table.insert(modes, "laser" :: Mode)
	end
	if has.light and has.laser then
		table.insert(modes, "both" :: Mode)
	end
	if has.infrared and not night then
		table.insert(modes, "infrared" :: Mode)
	end
	return modes
end

-- Without night vision the switch passes over the infrared: nobody would see
-- that it's on.
function Lamps.next(lamps: { Lamp }, mode: Mode, night: boolean?): Mode
	local modes = Lamps.modes(lamps, night)
	local new = modes[(table.find(modes, mode) or 1) % #modes + 1]
	return if new == "infrared" and not night then "off" else new
end

function Lamps.on(kind: string, mode: unknown): boolean
	return mode == kind or (mode == "both" and kind ~= "infrared")
end

-- How strongly a light shines into the eye that looks at it, 0 to 1. `off` is
-- how far the eye is from the middle of the beam, in degrees.
function Lamps.glare(off: number, distance: number): number
	local inBeam = math.clamp(1 - off / 35, 0, 1) ^ 2
	return inBeam * math.clamp(1.15 - distance / 260, 0, 1)
end

-- The same for a laser: only who looks almost straight into it sees it flash.
function Lamps.glint(off: number, distance: number): number
	return math.clamp(1 - off / 4, 0, 1) ^ 2 * math.clamp(1.1 - distance / 500, 0, 1)
end

return Lamps
