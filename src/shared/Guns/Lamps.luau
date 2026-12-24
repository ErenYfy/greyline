--!strict
-- The lights and lasers on a gun: which it has, where they sit, and what the
-- switch goes through. A part says so itself, with a point "Light" or "Laser".
local Gunsmith = require("../Gunsmith")
local Items = require("../Items")
local Types = require("./Types")

export type Mode = "off" | "light" | "laser" | "both"
export type Lamp = { kind: "light" | "laser", frame: CFrame } -- in the gun's space, -Z is the beam

local Lamps = {}

local ZERO = 180 -- studs where a laser's dot is on the spot the bullet goes

function Lamps.of(item: Items.Item, gun: Types.Gun): { Lamp }
	local found: { Lamp } = {}
	local muzzle = gun.rig.points.Muzzle
	local target = Vector3.new(muzzle.X, muzzle.Y, muzzle.Z - ZERO)
	for _, spot in Gunsmith.spots(item) do
		local points = spot.part and spot.part.points
		if points == nil or spot.closed then
			continue
		end
		if points.Light then
			local at = spot.frame * points.Light
			table.insert(found, { kind = "light" :: "light", frame = CFrame.new(at) })
		end
		if points.Laser then
			local at = spot.frame * points.Laser
			table.insert(found, { kind = "laser" :: "laser", frame = CFrame.lookAt(at, target) })
		end
	end
	return found
end

-- What the switch can be set to, in order.
function Lamps.modes(lamps: { Lamp }): { Mode }
	local has: { [string]: boolean } = {}
	for _, lamp in lamps do
		has[lamp.kind] = true
	end
	local modes: { Mode } = { "off" }
	if has.light then
		table.insert(modes, "light" :: Mode)
	end
	if has.laser then
		table.insert(modes, "laser" :: Mode)
	end
	if has.light and has.laser then
		table.insert(modes, "both" :: Mode)
	end
	return modes
end

function Lamps.next(lamps: { Lamp }, mode: Mode): Mode
	local modes = Lamps.modes(lamps)
	return modes[(table.find(modes, mode) or 1) % #modes + 1]
end

function Lamps.on(kind: string, mode: unknown): boolean
	return mode == kind or mode == "both"
end

-- How strongly a light shines into the eye that looks at it, 0 to 1. `off` is
-- how far the eye is from the middle of the beam, in degrees.
function Lamps.glare(off: number, distance: number): number
	local inBeam = math.clamp(1 - off / 35, 0, 1) ^ 2
	return inBeam * math.clamp(1.15 - distance / 260, 0, 1)
end

return Lamps
