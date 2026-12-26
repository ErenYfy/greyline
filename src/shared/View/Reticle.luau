--!strict
-- The lit mark in a sight: which one each sight has, and where on its glass it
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
	lit: boolean, -- glows by itself; else it's etched, and dark
}

export type Glass = { at: Vector3, wide: number, high: number } -- the side towards the eye, in the gun's space

local Reticle = {}

local RED = { 255, 44, 30 }
local DARK = { 12, 12, 12 }

local RING: Mark = {
	dot = 0.18,
	ring = 1.25,
	thick = 0.12,
	lines = {
		{ x = 0, y = 0.74, w = 0.12, h = 0.24 },
		{ x = 0, y = -0.74, w = 0.12, h = 0.24 },
		{ x = 0.74, y = 0, w = 0.24, h = 0.12 },
		{ x = -0.74, y = 0, w = 0.24, h = 0.12 },
	},
	colour = RED,
	lit = true,
}
local DOT: Mark = { dot = 0.24, lines = {}, colour = RED, lit = true }

-- Thin lines with a gap in the middle and thick ones further out, and marks to
-- hold over by. In a scope everything is as much larger as what is behind it.
local function etched(zoom: number): Mark
	local lines: { Line } = {}
	local thin, thick, far = 0.055, 0.2, 14
	for _, side in { -1, 1 } do
		table.insert(lines, { x = side * 2.2, y = 0, w = 3.6, h = thin })
		table.insert(lines, { x = side * (4 + far / 2), y = 0, w = far, h = thick })
	end
	table.insert(lines, { x = 0, y = -2.2, w = thin, h = 3.6 })
	table.insert(lines, { x = 0, y = -(4 + far / 2), w = thick, h = far })
	table.insert(lines, { x = 0, y = 2.2, w = thin, h = 3.6 })
	for i = 1, 3 do
		table.insert(lines, { x = 0, y = -i, w = 0.7 - i * 0.12, h = thin })
	end
	return { dot = if zoom < 5 then 0.16 else 0.1, lines = lines, colour = DARK, lit = false }
end
local CLOSE, FAR = etched(4), etched(8)

local SCOPE = 1.4 -- zoom from which a sight is a scope

function Reticle.mark(id: string, zoom: number): Mark
	if zoom >= SCOPE then
		return if zoom < 5 then CLOSE else FAR
	end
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
