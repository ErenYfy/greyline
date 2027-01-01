--!strict
-- The legs of a bipod, seen from outside: along the barrel while somebody carries
-- the gun, and down once they lie behind it. The models have them down.
local Bipods = {}

Bipods.TIME = 0.35 -- seconds to fold or unfold them

local LEGS = { LegLeft = true, LegRight = true, Bipod = true, Legs = true, BipodLegs = true }
local INSIDE = { Legs = true, BipodLegs = true } -- slide up into the grip they are part of
local CLOSE = 0.45 -- of their width, once two legs in one mesh lie side by side
local GAP = 0.035 -- studs from the middle to each leg that is a mesh of its own
local CLAMP = 0.1 -- studs from the top of the mesh down to where they turn
local TUCK = 0.07 -- studs closer to the barrel, folded
local FOOT = 0.11 -- studs along the barrel; a mesh longer than that has its legs slanting forward
local UP = 0.9 -- of their length, for those that slide

-- Whether this mesh of a gun or a part is one that folds. Some models have theirs
-- along the barrel already.
function Bipods.is(mesh: string, size: Vector3): boolean
	return LEGS[mesh] == true and size.Y > size.Z * 1.2
end

-- Where the mesh goes and how big it is then. `rest` and `size` are with the legs
-- down, `muzzle` is how far in front the barrel ends, `down` 0 to 1.
function Bipods.at(mesh: string, rest: CFrame, size: Vector3, muzzle: number, down: number): (CFrame, Vector3)
	if down >= 1 then
		return rest, size
	end
	local up = 1 - math.max(down, 0)
	up = up * up * (3 - 2 * up)
	if INSIDE[mesh] then
		return rest * CFrame.new(0, size.Y * UP * up, 0), size
	end
	local top = rest.Position + Vector3.new(0, size.Y / 2 - CLAMP, 0)
	local way = if top.Z - size.Y < muzzle then -1 else 1 -- to the back when the barrel is too short
	top += Vector3.new(0, TUCK * up, 0)
	if mesh == "Bipod" then
		local raked = math.max(size.Z - FOOT, 0)
		local hinge = Vector3.new(0, size.Y / 2 - CLAMP, raked / 2)
		local turn = up * (way * math.pi / 2 - math.atan2(raked, size.Y))
		local thin = Vector3.new(size.X * (1 + (CLOSE - 1) * up), size.Y, size.Z)
		return CFrame.new(top + Vector3.new(0, 0, raked / 2))
			* CFrame.Angles(turn, 0, 0)
			* CFrame.new(-hinge)
			* rest.Rotation,
			thin
	end
	local swing = CFrame.Angles(way * up * math.pi / 2, 0, 0)
	-- One slanting leg: straight first, from where it starts under the barrel.
	local side = if rest.X < 0 then -1 else 1
	local thick = size.Z
	local slant = math.atan2(math.max(size.X - thick, 0), size.Y)
	local hinge = Vector3.new(rest.X - side * (size.X - thick) / 2, top.Y - TUCK * up, rest.Z)
	local to = Vector3.new(side * (GAP + thick / 2), top.Y, rest.Z)
	return CFrame.new(hinge:Lerp(to, up)) * swing * CFrame.Angles(0, 0, -side * slant * up) * CFrame.new(
		-hinge
	) * rest,
		size
end

return Bipods
