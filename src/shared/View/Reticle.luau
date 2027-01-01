--!strict
-- The lit mark in a sight without zoom (View/Scopes has the others): which one each sight has, and where on its glass it
-- stands. It hangs far ahead on the line of the sights, so it stays on what will
-- be hit however the gun moves, and is gone once the eye no longer looks
-- through the glass. The models come with clear lenses and nothing on them.
local GunPose = require("./GunPose")
local Guns = require("../Guns")

export type Line = { -- a bar of light, degrees seen from the eye
	x: number,
	y: number, -- up
	w: number,
	h: number,
}
export type Mark = {
	dot: number?, -- how wide, degrees
	ring: number?, -- how wide, degrees
	thick: number?, -- of the ring
	lines: { Line },
	colour: { number },
}

export type Glass = { at: Vector3, wide: number, high: number } -- the side towards the eye, in the gun's space

local Reticle = {}

local RED = { 255, 20, 10 }

local RING: Mark = {
	dot = 0.32,
	ring = 1.9,
	thick = 0.17,
	lines = {
		{ x = 0, y = 1.1, w = 0.16, h = 0.28 },
		{ x = 0, y = -1.1, w = 0.16, h = 0.28 },
		{ x = 1.1, y = 0, w = 0.28, h = 0.16 },
		{ x = -1.1, y = 0, w = 0.28, h = 0.16 },
	},
	colour = RED,
}
local DOT: Mark = { dot = 0.46, lines = {}, colour = RED }

function Reticle.mark(id: string): Mark
	return if string.find(id, "holo", 1, true) then RING else DOT
end

-- Where on the glass it is seen, from the middle of it: studs right and up. Nil
-- when the gun points so far off that the line never goes through.
-- `gunFrame` is the gun as seen from the eye.
function Reticle.place(gun: Guns.Gun, glass: Glass, gunFrame: CFrame): (Vector3?, number)
	local eye = gunFrame:Inverse().Position
	local rear, front = gun.rig.points.RearAperture, gun.rig.points.FrontPost
	local target = rear + (front - rear).Unit * GunPose.ZERO
	local way = target - eye
	if way.Z > -1e-3 or eye.Z <= glass.at.Z then
		return nil, 0
	end
	local at = eye + way * ((glass.at.Z - eye.Z) / way.Z) - glass.at
	if math.abs(at.X) > glass.wide or math.abs(at.Y) > glass.high then
		return nil, 0
	end
	return Vector3.new(at.X, at.Y, 0), eye.Z - glass.at.Z
end

-- Where what will be hit is on the screen, from the middle of it: right and down,
-- as shares of its height. `field` is how high the view is, in degrees.
function Reticle.onScreen(gun: Guns.Gun, gunFrame: CFrame, field: number): (number, number)
	local rear, front = gun.rig.points.RearAperture, gun.rig.points.FrontPost
	local at = gunFrame * (rear + (front - rear).Unit * GunPose.ZERO)
	local high = 2 * math.tan(math.rad(field / 2)) * math.max(-at.Z, 1e-3)
	return at.X / high, -at.Y / high
end

-- The glass on the screen, from the middle of it: its middle right and down, and
-- half its size, as shares of the screen's height.
function Reticle.window(glass: Glass, gunFrame: CFrame, field: number): (number, number, number, number)
	local at = gunFrame * glass.at
	local high = 2 * math.tan(math.rad(field / 2)) * math.max(-at.Z, 1e-3)
	return at.X / high, -at.Y / high, glass.wide / 2 / high, glass.high / 2 / high
end

-- The lens the sights look through, out of all on the gun: `boxes` are their
-- sizes and places in the gun's own space.
function Reticle.through(gun: Guns.Gun, boxes: { { at: CFrame, size: Vector3 } }): (Glass?, number)
	local rear, front = gun.rig.points.RearAperture, gun.rig.points.FrontPost
	local way = (front - rear).Unit
	local best: Glass?, which, closest = nil, 0, math.huge
	for i, box in boxes do
		local x, y, z = box.at.XVector, box.at.YVector, box.at.ZVector
		local size = box.size
		local wide = math.abs(x.X) * size.X + math.abs(y.X) * size.Y + math.abs(z.X) * size.Z
		local high = math.abs(x.Y) * size.X + math.abs(y.Y) * size.Y + math.abs(z.Y) * size.Z
		local long = math.abs(x.Z) * size.X + math.abs(y.Z) * size.Y + math.abs(z.Z) * size.Z
		local at = box.at.Position + Vector3.new(0, 0, long / 2)
		local on = rear + way * ((at.Z - rear.Z) / way.Z)
		local off = (Vector3.new(at.X, at.Y, 0) - Vector3.new(on.X, on.Y, 0)).Magnitude
		if off < math.max(wide, high) / 2 and off < closest then
			best, which, closest = { at = at, wide = wide, high = high }, i, off
		end
	end
	return best, which
end

return Reticle
