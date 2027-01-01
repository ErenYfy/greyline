--!strict
-- Doors that open. Areas place them with Sketch:door, server/Doors runs them
-- and client/Doors swings what you see.
--
-- A door's origin is its hinge, the leaf goes along +X when it's shut.
local Ease = require("../Core/Ease")
local Props = require("./Props")

export type Material = "wood" | "metal" | "glass"

local Doors = {}

Doors.REACH = 8 -- studs from someone's middle to the middle of the leaf
Doors.WIDE = 94 -- degrees a door swings open
Doors.TIME = 0.55 -- seconds that takes
Doors.SLOW = 42 -- degrees per second while someone eases it open or shut
Doors.ASIDE = 60 -- opened less than this, it's still in the way
Doors.PRESSED = 38 -- degrees a handle turns down

-- Kicking one in. Steel that is locked never gives, a wooden lock after a few.
Doors.KICK = {
	REACH = 4.6, -- studs from the middle of the body to the leaf
	AGAIN = 0.95, -- seconds between two
	LOCK = { 3, 5 }, -- kicks a wooden lock takes
	PULL = 2, -- kicks for one that isn't locked, but opens towards them
	BEHIND = 4, -- studs behind it somebody is hit by it
	FLINCH = 13, -- and where they still start
}
Doors.BURST = 0.24 -- seconds a kicked door takes to fly open
Doors.LOOSE = 7 -- degrees one with a broken lock always stands open

local MATERIALS: { [string]: Material } = {
	front_door = "wood",
	glass_door = "glass",
	house_door = "wood",
	inner_door = "wood",
	steel_door = "metal",
}

function Doors.material(prop: string): Material
	return MATERIALS[prop] or "metal"
end

-- Why a locked door stays shut, for who tries it: what they have to look for.
function Doors.why(mains: boolean, key: string?): string
	if mains then
		return "No power. The main switch is in the Signal Box"
	end
	return if key then `Locked. Needs the {key}` else "Shut"
end

export type Leaf = { size: { number }, middle: { number } }

function Doors.leaf(prop: string): Leaf?
	local box = Props[prop]
	if box == nil then
		return nil
	end
	local size, middle = {}, {}
	for i = 1, 3 do
		size[i] = box.high[i] - box.low[i]
		middle[i] = (box.high[i] + box.low[i]) / 2
	end
	size[3] = math.min(size[3], 0.3) -- without its handles, so nobody gets caught on them
	return { size = size, middle = middle }
end

-- Which way it opens for someone at this place: away from them.
function Doors.away(hinge: CFrame, from: Vector3): number
	return if hinge:PointToObjectSpace(from).Z > 0 then 1 else -1
end

-- Whether a boot can open this locked door. One with a key can't be kicked in, or
-- nobody would need the key, unless the map says that its lock is `Weak`. One
-- somebody barred from inside has no key and only opens that way.
function Doors.gives(model: Instance): boolean
	return model:GetAttribute("Material") ~= "metal"
		and model:GetAttribute("Mains") == nil
		and not model:GetAttribute("Mains") -- steel, with an electric lock
		and (model:GetAttribute("Key") == nil or model:GetAttribute("Weak") == true)
end

-- Whether a raid finds this door barred: a few of the wooden ones that are shut.
function Doors.barred(material: Material, turn: number, draw: number): boolean
	return material == "wood" and turn == 0 and draw < 0.08
end

-- Kicks it takes to get in, or nil when it holds out. `draw` is a random number
-- from 0 to 1, `toward` says that it opens towards whoever kicks.
function Doors.kicks(material: Material, locked: boolean, toward: boolean, draw: number): number?
	local kick = Doors.KICK
	if not locked then
		return if toward and material ~= "glass" then kick.PULL else 1
	elseif material == "metal" then
		return nil
	end
	local least, most = kick.LOCK[1], kick.LOCK[2]
	return if material == "glass" then 1 else math.min(most, least + math.floor(draw * (most - least + 1)))
end

-- From somebody's middle to the nearest place on the leaf, as it stands now.
function Doors.far(leaf: CFrame, size: Vector3, from: Vector3): number
	local at = leaf:PointToObjectSpace(from)
	local half = size / 2
	local on = Vector3.new(math.clamp(at.X, -half.X, half.X), 0, math.clamp(at.Z, -half.Z, half.Z))
	return ((at - on) * Vector3.new(1, 0, 1)).Magnitude
end

-- How hard somebody at this place is hit by a leaf that flies open to `way`
-- (1 or -1): 1 right behind it, 0 out of its way. `wide` is the width of the leaf.
function Doors.hits(hinge: CFrame, way: number, wide: number, at: Vector3): number
	local place = hinge:PointToObjectSpace(at)
	local behind = -place.Z * way
	if behind < -0.5 or place.X < -1 or place.X > wide + 1 or place.Y < -1 or place.Y > 8 then
		return 0
	end
	return math.clamp((Doors.KICK.BEHIND - behind) / 1.5, 0, 1)
end

-- These stay the way the map has them: daylight falls in through the first four,
-- and the last has a lock that something else opens.
Doors.STAY = {
	n9_street = true,
	n9_yard = true,
	flats_front = true,
	flats_back = true,
	n9_ground_left_front = true,
} :: { [string]: boolean }

-- The leaves of a way out (Raid/Extracts) with a key. They open for everybody
-- once somebody used it there, and stay open; nobody has to touch them.
Doors.GATES = {
	way_gate_left = "freight_gate",
	way_gate_right = "freight_gate",
} :: { [string]: string }

-- What a raid finds of a door the map leaves open: shut, a crack, or open as it
-- was built. `draw` is a random number from 0 to 1.
function Doors.found(ajar: number, draw: number): number
	if math.abs(ajar) < Doors.ASIDE or draw > 0.68 then
		return ajar
	end
	return if draw < 0.5 then 0 else math.sign(ajar) * (6 + (draw - 0.5) * 100)
end

-- Degrees a kicked door is off its place, `since` seconds after a kick it held.
function Doors.shudder(since: number): number
	return if since < 0 or since > 0.5 then 0 else 1.6 * math.sin(since * 55) * math.exp(-since / 0.09)
end

-- Degrees it stands at `since` seconds after somebody pushed it. It flies open
-- and swings a little at the end; shut, it falls into its frame and stops dead.
-- One that was kicked flies against the wall and comes back a little.
function Doors.swing(from: number, goal: number, since: number, burst: boolean?): number
	if burst then
		local on = math.clamp(since / Doors.BURST, 0, 1)
		local after = math.max(0, since - Doors.BURST)
		local back = 0.13 * math.abs(math.sin(after * 9)) * math.exp(-after / 0.16)
		return from + (goal - from) * (on ^ 0.8 - back)
	end
	local share = if goal == 0
		then math.clamp(since / Doors.TIME, 0, 1) ^ 1.6
		else Ease.land(since, -0.12, Doors.TIME, 0.35)
	local start = if goal == 0 then 0 else Ease.land(0, -0.12, Doors.TIME, 0.35)
	return from + (goal - from) * (share - start) / (1 - start)
end

-- Where a door stands that is turned this many degrees from shut.
function Doors.at(hinge: CFrame, turn: number): CFrame
	return hinge * CFrame.Angles(0, math.rad(turn), 0)
end

return Doors
