--!strict
-- How the gun's own moving parts sit: bolt, trigger, selector, bolt catch and
-- charging handle. Returns each part's change in the gun's space.
local Ease = require("../Core/Ease")
local Guns = require("../Guns")

export type Input = {
	sinceShot: number, -- seconds since the last shot
	boltOpen: boolean,
	stuck: boolean?, -- on a jammed round, half open
	trigger: number, -- 0..1
	mode: Guns.FireMode,
	boltCatch: number,
	charge: number, -- charging handle, 0..1
}

local GunParts = {}

GunParts.BOLT_TRAVEL = 0.26 -- studs, 73 mm

local STUCK = 0.45
local BOLT_BACK, BOLT_HOME = 0.022, 0.058 -- seconds after the shot

local SELECTOR: { [Guns.FireMode]: number } = { safe = 0, semi = -90, auto = -180 }

function GunParts.boltBack(input: Input): number
	local cycle = 0
	if input.sinceShot < BOLT_BACK then
		cycle = input.sinceShot / BOLT_BACK
	elseif input.boltOpen then
		cycle = 1
	elseif input.stuck then
		cycle = STUCK
	elseif input.sinceShot < BOLT_HOME then
		cycle = 1 - (input.sinceShot - BOLT_BACK) / (BOLT_HOME - BOLT_BACK)
	end
	return math.max(cycle, input.charge)
end

local function about(pivot: Vector3, rotation: CFrame): CFrame
	return CFrame.new(pivot) * rotation * CFrame.new(-pivot)
end

function GunParts.solve(gun: Guns.Gun, input: Input): { [string]: CFrame }
	local pivots = gun.rig.pivots
	local moved: { [string]: CFrame } = {
		Bolt = CFrame.new(0, 0, GunParts.BOLT_TRAVEL * GunParts.boltBack(input)),
	}
	if pivots.ChargingHandle then
		moved.ChargingHandle = CFrame.new(0, 0, GunParts.BOLT_TRAVEL * input.charge)
	end
	if pivots.Trigger then
		moved.Trigger =
			about(pivots.Trigger, CFrame.Angles(math.rad(-14 * Ease.clamp01(input.trigger)), 0, 0))
	end
	if pivots.Selector then
		moved.Selector = about(pivots.Selector, CFrame.Angles(math.rad(SELECTOR[input.mode]), 0, 0))
	end
	if pivots.BoltCatch then
		moved.BoltCatch = about(pivots.BoltCatch, CFrame.Angles(0, 0, math.rad(8 * input.boltCatch)))
	end
	return moved
end

return GunParts
