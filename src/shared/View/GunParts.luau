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
	lift: number?, -- a bolt handle turned up, 0..1
	open: number?, -- cylinder or barrels, 0..1
}

local GunParts = {}

GunParts.BOLT_TRAVEL = 0.26 -- studs, 73 mm
local SLIDE_TRAVEL = 0.15

local STUCK = 0.45
local LIFT = 60 -- degrees
local TIP = 35 -- degrees
local SWING = 0.13 -- studs
local BOLT_BACK, BOLT_HOME = 0.022, 0.058 -- seconds after the shot

local SELECTOR: { [Guns.FireMode]: number } = { safe = 0, semi = -90, auto = -180 }

-- How far the hand pulls to rack this gun.
function GunParts.travel(rig: Guns.Rig): number
	return if rig.pivots.ChargingHandle or rig.pivots.Bolt then GunParts.BOLT_TRAVEL else SLIDE_TRAVEL
end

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

-- A bolt `back` and turned up by `lift`, 0 to 1 each.
function GunParts.bolt(back: number, lift: number): CFrame
	return CFrame.new(0, 0, GunParts.BOLT_TRAVEL * back) * CFrame.Angles(0, 0, math.rad(LIFT * lift))
end

function GunParts.solve(gun: Guns.Gun, input: Input): { [string]: CFrame }
	local rig = gun.rig
	local pivots = rig.pivots
	-- Only a gun that loads itself throws its bolt back.
	local back = if gun.action == "self"
			and gun.reload ~= "cylinder"
			and gun.reload ~= "breakOpen"
		then GunParts.boltBack(input)
		else input.charge
	local moved: { [string]: CFrame } = {
		Bolt = GunParts.bolt(back, input.lift or 0),
		Slide = CFrame.new(0, 0, SLIDE_TRAVEL * back),
	}
	moved.BoltHandle = moved.Bolt -- some models have it on its own
	if gun.action == "pump" then
		moved.Pump = CFrame.new(0, 0, GunParts.BOLT_TRAVEL * input.charge)
	end
	local open = input.open or 0
	if gun.reload == "breakOpen" then
		local tip = about(rig.pivots.Magazine, CFrame.Angles(math.rad(-TIP * open), 0, 0))
		moved.Barrel, moved.Muzzle, moved.Receiver_Wood = tip, tip, tip
	elseif gun.reload == "cylinder" and pivots.Cylinder then
		moved.Cylinder = CFrame.new(-SWING * open, -SWING * 0.6 * open, 0)
	end
	if pivots.ChargingHandle then
		moved.ChargingHandle = CFrame.new(0, 0, GunParts.BOLT_TRAVEL * input.charge)
	end
	if pivots.Trigger then
		moved.Trigger =
			about(pivots.Trigger, CFrame.Angles(math.rad(-14 * Ease.clamp01(input.trigger)), 0, 0))
	end
	-- The angles are for the rifles that have this kind of bolt catch as well.
	if pivots.Selector and pivots.BoltCatch then
		moved.Selector = about(pivots.Selector, CFrame.Angles(math.rad(SELECTOR[input.mode]), 0, 0))
	end
	if pivots.BoltCatch then
		moved.BoltCatch = about(pivots.BoltCatch, CFrame.Angles(0, 0, math.rad(8 * input.boltCatch)))
	end
	return moved
end

return GunParts
