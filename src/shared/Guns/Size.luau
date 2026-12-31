--!strict
-- How big a gun is drawn. The body's arms are a stud wide, about three times a
-- real one, so a gun in its real size looks like a toy in them. Seen from outside,
-- in the hands of players, enemies and your soldier in the menus, and on the
-- ground, all of them are bigger by the same share, with their magazine and parts.
-- In your own view a long gun is right before the eye and big enough; a pistol
-- isn't. Only the picture and the hands know this. What a gun does comes from Make.
local Types = require("./Types")

local Size = {}

Size.SCALE = 1.35 -- times as big as the real one, seen from outside
Size.VIEW = { pistol = 1.3 } :: { [string]: number } -- in your own view, by how it's held

local function bigger(points: { [string]: Vector3 }, scale: number): { [string]: Vector3 }
	local new = {}
	for name, at in points do
		new[name] = at * scale
	end
	return new
end

local function also(at: Vector3?, scale: number): Vector3?
	return if at then at * scale else nil
end

local made: { [Types.Gun]: { [number]: Types.Gun } } = setmetatable({}, { __mode = "k" }) :: any

local function scaled(gun: Types.Gun, scale: number): Types.Gun
	if scale == 1 then
		return gun
	end
	local sizes = made[gun] or {}
	made[gun] = sizes
	local known = sizes[scale]
	if known then
		return known
	end
	local rig, drill = gun.rig, table.clone(gun.drill)
	local grips = table.clone(rig.grips)
	local under: { Vector3 } = {}
	for i, at in rig.grips.under do
		under[i] = at * scale
	end
	grips.under = under
	grips.magazine, grips.handle = also(grips.magazine, scale), also(grips.handle, scale)
	grips.hold = also(grips.hold, scale)
	if grips.busy then
		local busy = {}
		for i, ends in grips.busy do
			busy[i] = { ends[1] * scale, ends[2] * scale }
		end
		grips.busy = busy
	end
	drill.back *= scale
	drill.hinge, drill.latch = also(drill.hinge, scale), also(drill.latch, scale)
	local new = table.clone(gun)
	new.drill = drill
	new.rig = {
		points = bigger(rig.points, scale),
		pivots = bigger(rig.pivots, scale),
		min = rig.min * scale,
		max = rig.max * scale,
		grips = grips,
	}
	sizes[scale] = new
	return new
end

-- The same gun with everything that says where something is on it further apart.
-- Poses made with it (View/CarryPose, BodyPose, GunParts) fit the bigger pieces.
function Size.gun(gun: Types.Gun): Types.Gun
	return scaled(gun, Size.SCALE)
end

-- How much bigger it is in your own view, and the gun for that (View/GunPose).
function Size.own(gun: Types.Gun): (Types.Gun, number)
	local scale = Size.VIEW[gun.hold] or 1
	return scaled(gun, scale), scale
end

-- Where a piece belongs on the bigger gun. The piece itself is as much bigger.
function Size.at(rest: CFrame, scale: number?): CFrame
	return rest + rest.Position * ((scale or Size.SCALE) - 1)
end

return Size
