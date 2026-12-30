--!strict
-- How big a gun is outside first person: in the hands of players, enemies and
-- your soldier in the menus, and on the ground, with its magazine and parts. The body's arms are a stud wide,
-- about three times a real one, so a gun in its real size looks like a toy there.
-- Only the picture and the hands know this. What a gun does comes from Make, and
-- your own view (View/GunPose) has the gun in its real size, right before the eye.
local Types = require("./Types")

local Size = {}

Size.SCALE = 1.35 -- times as big as the real one

local function bigger(points: { [string]: Vector3 }): { [string]: Vector3 }
	local new = {}
	for name, at in points do
		new[name] = at * Size.SCALE
	end
	return new
end

local function also(at: Vector3?): Vector3?
	return if at then at * Size.SCALE else nil
end

local made: { [Types.Gun]: Types.Gun } = setmetatable({}, { __mode = "k" }) :: any

-- The same gun with everything that says where something is on it further apart.
-- Poses made with it (View/CarryPose, BodyPose, GunParts) fit the bigger pieces.
function Size.gun(gun: Types.Gun): Types.Gun
	local known = made[gun]
	if known then
		return known
	end
	local rig, drill = gun.rig, table.clone(gun.drill)
	local grips = table.clone(rig.grips)
	local under: { Vector3 } = {}
	for i, at in rig.grips.under do
		under[i] = at * Size.SCALE
	end
	grips.under = under
	grips.magazine, grips.handle = also(grips.magazine), also(grips.handle)
	drill.back *= Size.SCALE
	drill.hinge, drill.latch = also(drill.hinge), also(drill.latch)
	local new = table.clone(gun)
	new.drill = drill
	new.rig = {
		points = bigger(rig.points),
		pivots = bigger(rig.pivots),
		min = rig.min * Size.SCALE,
		max = rig.max * Size.SCALE,
		grips = grips,
	}
	made[gun] = new
	return new
end

-- Where a piece belongs on the bigger gun. The piece itself is Size.SCALE as big.
function Size.at(rest: CFrame): CFrame
	return rest + rest.Position * (Size.SCALE - 1)
end

return Size
