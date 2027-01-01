--!strict
-- How the gun's own moving parts sit: bolt, slide, trigger, hammer, cylinder,
-- feed cover and charging handle. Returns each part's change in the gun's space.
local Ease = require("../Core/Ease")
local Hinges = require("../Gunsmith/Hinges")
local Guns = require("../Guns")

export type Input = {
	sinceShot: number, -- seconds since the last shot
	boltOpen: boolean,
	stuck: Guns.Jam?, -- what holds it
	trigger: number, -- 0..1
	mode: Guns.FireMode,
	boltCatch: number,
	charge: number, -- charging handle, 0..1
	lift: number?, -- a bolt handle turned up, 0..1
	open: number?, -- cylinder, barrels or feed cover, 0..1
	rested: number?, -- the legs of a bipod, 0 folded to 1 down
}

local GunParts = {}

local MILLIMETRE = 3.57 / 1000 -- studs
-- How far back a jam leaves the bolt. A dud leaves it shut, which looks like nothing.
local STUCK: { [Guns.Jam]: number } = { dud = 0, case = 0.38, feed = 0.55, stuck = 0.1 }
local TIP = 35 -- degrees
local COVER = 68 -- degrees
local SWING = 95 -- degrees the crane turns
local COCK = 38 -- degrees a hammer goes back
local BOLT_BACK, BOLT_HOME = 0.022, 0.058 -- seconds after the shot
local TURN = 0.07 -- seconds for the next chamber to come up

local SELECTOR: { [Guns.FireMode]: number } = { safe = 0, semi = -90, auto = -180 }

-- How far the action of this gun goes back, in studs.
function GunParts.travel(gun: Guns.Gun): number
	return gun.drill.back * MILLIMETRE
end

-- A gun that shoots faster has to be home before the next round.
function GunParts.boltBack(input: Input, rpm: number?): number
	local pace = math.min(1, 55 / (rpm or 60) / BOLT_HOME)
	local back, home = BOLT_BACK * pace, BOLT_HOME * pace
	local cycle = 0
	if input.sinceShot < back then
		cycle = input.sinceShot / back
	elseif input.boltOpen then
		cycle = 1
	elseif input.stuck and STUCK[input.stuck] > 0 then
		cycle = STUCK[input.stuck]
	elseif input.sinceShot < home then
		cycle = 1 - (input.sinceShot - back) / (home - back)
	end
	return math.max(cycle, input.charge)
end

local function about(pivot: Vector3, rotation: CFrame): CFrame
	return CFrame.new(pivot) * rotation * CFrame.new(-pivot)
end

-- A bolt `back` and turned up by `lift`, 0 to 1 each.
function GunParts.bolt(gun: Guns.Gun, back: number, lift: number): CFrame
	return CFrame.new(0, 0, GunParts.travel(gun) * back)
		* CFrame.Angles(0, 0, math.rad((gun.drill.lift or 0) * lift))
end

-- Turned up first, then back: `open` for both together.
function GunParts.opened(open: number): (number, number)
	return math.clamp((open - 0.3) / 0.7, 0, 1), math.clamp(open / 0.3, 0, 1)
end

-- The part of a gun that opens for loading: barrels, cylinder or feed cover.
function GunParts.hinged(gun: Guns.Gun, open: number): CFrame
	local pivots = gun.rig.pivots
	local cylinder: Vector3? = pivots.Cylinder
	if gun.reload == "breakOpen" then
		return about(gun.drill.hinge or pivots.Magazine, CFrame.Angles(math.rad(-TIP * open), 0, 0))
	elseif gun.reload == "cylinder" and cylinder then
		-- The crane's pin is low on the left of the frame.
		local pin = cylinder + Vector3.new(-0.03, -0.085, 0)
		return about(pin, CFrame.Angles(0, 0, math.rad(SWING * open)))
	elseif gun.drill.hinge then
		return about(gun.drill.hinge, CFrame.Angles(math.rad(-COVER * open), 0, 0))
	end
	return CFrame.new()
end

-- What is caught in the port, each with its mouth ahead: an empty case standing up
-- out of it, or two rounds across each other.
local STANDING = {
	CFrame.new(0.045, 0.05, 0.01) * CFrame.Angles(math.rad(62), math.rad(-38), 0),
}
local CROSSED = {
	CFrame.new(0.02, 0.03, -0.03) * CFrame.Angles(math.rad(24), math.rad(-16), 0),
	CFrame.new(0.012, -0.005, 0.03) * CFrame.Angles(math.rad(6), math.rad(10), 0),
}
local NOTHING: { CFrame } = {}

function GunParts.caught(gun: Guns.Gun, stuck: Guns.Jam?): { CFrame }
	local list = if stuck == "case" then STANDING elseif stuck == "feed" then CROSSED else NOTHING
	local found = {}
	for i, at in list do
		found[i] = CFrame.new(gun.rig.points.Port) * at
	end
	return found
end

function GunParts.solve(gun: Guns.Gun, input: Input): { [string]: CFrame }
	local pivots, drill = gun.rig.pivots, gun.drill
	local travel = GunParts.travel(gun)
	local loads = gun.action == "self" and gun.reload ~= "cylinder" and gun.reload ~= "breakOpen"
	-- Only a gun that loads itself throws its bolt back.
	local back = if loads then GunParts.boltBack(input, gun.rpm) else input.charge
	-- What the hand pulls, when it isn't the bolt.
	local pulled = CFrame.new(0, 0, travel * (if drill.along then back else input.charge))
	local bolt = GunParts.bolt(gun, if drill.still then input.charge else back, input.lift or 0)
	local moved: { [string]: CFrame } = {
		Bolt = bolt,
		BoltHandle = bolt, -- some models have it on its own
		Slide = CFrame.new(0, 0, travel * back),
		ChargingHandle = pulled,
	}
	if gun.action == "pump" then
		moved.Pump = CFrame.new(0, 0, travel * input.charge)
	end
	local open = input.open or 0
	local cylinder: Vector3? = pivots.Cylinder
	if gun.reload == "breakOpen" then
		local tip = GunParts.hinged(gun, open)
		moved.Barrel, moved.Muzzle, moved.Receiver_Wood = tip, tip, tip
	elseif gun.reload == "cylinder" and cylinder then
		-- One chamber further with every shot; a sixth of a turn looks the same again.
		local turned = Ease.smooth(input.sinceShot / TURN) * 60 % 60
		moved.Cylinder = GunParts.hinged(gun, open) * about(cylinder, CFrame.Angles(0, 0, math.rad(turned)))
	elseif drill.hinge then
		local lifted = GunParts.hinged(gun, open)
		moved.Cover = lifted
		if drill.sight then
			moved.SightRear = lifted
		end
	end
	local hinge = if gun.legs then Hinges.list[gun.legs] else nil
	local pin: Vector3? = pivots.Bipod
	if hinge and pin then
		-- Gunsmith/Pieces puts them there folded.
		local down = Ease.smooth(input.rested or 0)
		moved.Bipod = if hinge.slides
			then CFrame.new(0, -hinge.slides * down, 0)
			else about(pin, CFrame.Angles(-math.pi / 2 * down, 0, 0))
	end
	if pivots.Hammer then
		-- The slide pushes it back; a revolver's falls with the shot.
		local cocked = if loads then back else 1 - Ease.smooth(input.sinceShot / 0.04)
		moved.Hammer = about(pivots.Hammer, CFrame.Angles(math.rad(COCK * cocked), 0, 0))
	end
	if pivots.Trigger then
		moved.Trigger =
			about(pivots.Trigger, CFrame.Angles(math.rad(-14 * Ease.clamp01(input.trigger)), 0, 0))
	end
	-- The angles are for the rifles that have this kind of bolt catch as well.
	if pivots.Selector and pivots.BoltCatch and gun.action == "self" then
		moved.Selector = about(pivots.Selector, CFrame.Angles(math.rad(SELECTOR[input.mode]), 0, 0))
	elseif drill.shroud then
		moved.Selector = if drill.shroud == "turns" then bolt else GunParts.bolt(gun, back, 0)
	end
	if pivots.BoltCatch then
		moved.BoltCatch = about(pivots.BoltCatch, CFrame.Angles(0, 0, math.rad(8 * input.boltCatch)))
	end
	if pivots.SlideStop then
		-- Pressed down about a millimetre.
		moved.SlideStop = CFrame.new(0, -0.012 * input.boltCatch, 0)
	end
	return moved
end

return GunParts
