--!strict
-- How a shot looks from the outside: worked out from the powder it burns, the
-- length of the barrel and what sits on its end. No gun has numbers of its own.
local Ballistics = require("../Guns/Ballistics")
local Make = require("../Guns/Make")
local Types = require("../Guns/Types")

export type Device = Types.Device

export type Blast = {
	flash: number, -- studs, forwards; 0 is none to see
	jets: number, -- studs, out of the sides
	ways: { Vector3 }, -- where the jets go, seen from the muzzle
	lamp: number, -- how far it lights things up, share of the usual
	smoke: number, -- in front of the muzzle
	port: number, -- out of the ejection port
	dust: number, -- blown off ground close by, 0 for none
}

local Muzzle = {}

type Kind = {
	flash: number,
	jets: number,
	ways: { Vector3 },
	smoke: number,
	port: number,
	seen: number, -- share of the shots with any flash at all
}

local UP, SIDE = Vector3.new(0, 1, 0), Vector3.new(1, 0, 0)
local AHEAD = Vector3.new(0, 0, -1)

local KINDS: { [string]: Kind } = {
	bare = { flash = 1, jets = 0, ways = {}, smoke = 1, port = 1, seen = 1 },
	-- Prongs and slots tear the flash into small tongues that burn out at once.
	hider = {
		flash = 0.48,
		jets = 0.5,
		ways = { AHEAD + SIDE * 0.8 + UP * 0.5, AHEAD - SIDE * 0.8 + UP * 0.5, AHEAD - UP * 0.9 },
		smoke = 1,
		port = 1,
		seen = 0.85,
	},
	comp = {
		flash = 0.6,
		jets = 0.7,
		ways = { UP + SIDE * 0.7, UP - SIDE * 0.7 },
		smoke = 1.1,
		port = 1,
		seen = 1,
	},
	brake = {
		flash = 0.5,
		jets = 1,
		ways = { SIDE - AHEAD * 0.35, -SIDE - AHEAD * 0.35 },
		smoke = 1.25,
		port = 1,
		seen = 1,
	},
	-- The gas stays inside and comes back through the gun.
	silencer = { flash = 0, jets = 0, ways = {}, smoke = 0.45, port = 2.2, seen = 0 },
}

local METRE = Ballistics.STUDS
local USUAL = 1.7 -- grams of powder in the usual service round

-- What a muzzle part does, by the first word of its id.
local NAMES: { [string]: Device } = {
	supp = "silencer",
	brake = "brake",
	comp = "comp",
	fh = "hider",
	choke = "bare",
}

function Muzzle.device(id: string): Device?
	return NAMES[string.match(id, "^%a+") or ""]
end

local QUIET = 0.6 -- a gun this quiet has a silencer built in

function Muzzle.kind(gun: Types.Gun): Device
	if (gun.loud or 1) < QUIET then
		return "silencer"
	end
	return gun.device or "bare"
end

-- `chance` is 0 to 1 and different for every shot.
function Muzzle.blast(gun: Types.Gun, chance: number): Blast
	local kind = KINDS[Muzzle.kind(gun)]
	local powder = Make.rounds[gun.caliber].powder
	local points = gun.rig.points
	local barrel = math.max(0.05, (points.Port.Z - points.Muzzle.Z) / METRE)
	-- What hasn't burnt inside a short barrel burns in front of it.
	local unburnt = math.clamp(1.5 - 1.4 * barrel, 0.5, 1.4)
	local size = 0.62 * math.sqrt(powder) * unburnt * (0.8 + 0.4 * chance)
	local seen = chance < kind.seen
	return {
		flash = if seen then size * kind.flash else 0,
		jets = if seen then size * kind.jets else 0,
		ways = kind.ways,
		-- The gas glows inside the prongs even when no flame gets out.
		lamp = math.clamp(size * math.max(kind.flash, kind.jets) * (if seen then 1.5 else 0.7), 0, 1.8),
		smoke = math.clamp((powder / USUAL) ^ 0.4 * kind.smoke, 0.3, 2.4),
		port = math.clamp((powder / USUAL) ^ 0.25 * kind.port, 0.4, 2.2),
		dust = if powder > 4 or (kind == KINDS.brake and powder > 2.5)
			then math.clamp((powder / 5) ^ 0.5, 0.6, 1.8)
			else 0,
	}
end

return Muzzle
