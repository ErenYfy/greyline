--!strict
-- Hand moves that end at the mouth.
local Common = require("./Common")
local Ease = require("../../Core/Ease")
local HandPose = require("../HandPose")
local Using = require("../../Health/Using")

local about, fall, turned = Common.about, Common.fall, Common.turned
local FIST, FIST_LEFT, MOUTH = Common.FIST, Common.FIST_LEFT, Common.MOUTH

local Mouth = {}

local GRIP = 0.12 -- seconds a hand needs to close around something
local PUSHED = 0.16 -- of its length a bar comes out of the wrapper
local OPENER = Vector3.new(0.17, -0.03, 0.04) -- from a tin opener to the hand that works it
local TWISTS = 3 -- turns of the wrist until a cap is off

local function disc(at: CFrame, half: number, kind: Using.Cloth): Common.Bit
	return { at = at, size = Vector3.new(2 * half, 0.008, 2 * half), kind = kind, round = true }
end

-- Opened with one hand, eaten or drunk from with the other.
Mouth.taste = {
	plan = function(use: Using.Use, till: number): Common.Plan
		local beats: { Common.Beat } = {}
		local function beat(at: number, sound: string?, x: number, y: number, z: number?)
			table.insert(beats, { at = at, sound = sound, kick = Vector3.new(x, y, z or 0) })
		end
		local drink = use.opens == "cap" or use.feel == "can"
		local plan: any = { beats = beats, opened = 0.95, drink = drink }
		if use.opens == "cap" then
			plan.twist, plan.off = 0.2, 0.86
			local each = (plan.off - 0.06 - plan.twist) / TWISTS
			for i = 0, TWISTS - 1 do
				beat(plan.twist + (i + 0.3) * each, "cap_twist", if i == 0 then 0.03 else 0.015, 0)
			end
			beat(plan.off - 0.03, "cap_off", 0.01, -0.025)
			plan.opened = 1.02
		elseif use.opens == "tab" then
			plan.pull = 0.34
			plan.crack = if use.feel == "can" then 0.48 else 0.56
			beat(plan.crack, if use.feel == "can" then "can_open" else "tin_open", 0, 0.05, 0.02)
		elseif use.opens == "opener" then
			plan.opened = math.min(2.6, till * 0.5)
			plan.bites = Common.fit(0.35, plan.opened - 0.35, 0.36)
			local each = (plan.opened - 0.7) / plan.bites
			for i = 0, plan.bites - 1 do
				beat(0.35 + (i + 0.4) * each, "tin_bite", 0.012, -0.035)
			end
			beat(plan.opened - 0.3, "tin_open", 0, 0.03)
		else
			plan.rip = 0.42
			beat(plan.rip, "wrapper_tear", -0.05, 0.02)
		end
		plan.spoon = use.feel == "tin"
		plan.from = plan.opened + (if plan.spoon then 0.3 else 0.08)
		plan.count = Common.fit(plan.from, till, if use.opens == "cap" then 1.5 else 1.2)
		local each = (till - plan.from) / plan.count
		for i = 0, plan.count - 1 do
			local start = plan.from + i * each
			if drink then
				beat(start + 0.36 * each, "gulp", 0, 0.012)
				beat(start + 0.54 * each, "gulp", 0, 0.012)
			elseif plan.spoon then
				beat(start + 0.24 * each, "scrape", 0.012, -0.02)
				beat(start + 0.66 * each, "bite_soft", 0, 0.01)
			else
				beat(start + 0.45 * each, `bite_{use.feel or "soft"}`, 0, -0.03)
			end
		end
		return plan
	end,

	pose = function(
		plan: Common.Plan,
		use: Using.Use,
		t: number,
		till: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local pieces: { [string]: CFrame | false } = {}
		local bits: { Common.Bit } = {}
		local high = shape.size.Y
		local bar = use.opens == "wrap"
		-- A tin opener is worked by the right hand, so the left one has the tin.
		local side = if use.opens == "opener" then -1 else 1
		local fist = if side == 1 then FIST else FIST_LEFT
		-- A bar is held by one end and stands up from the fist.
		local stand = if bar
			then CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(90)) * CFrame.new(
				shape.size.X / 2,
				0,
				0
			)
			else CFrame.new()
		high = if bar then shape.size.X else high
		-- With every bite a bar gets shorter: it sinks into the fist.
		local sink = 0
		local looks = if bar and use.inside then PUSHED * high else 0
		local loose = use.piece and shape.pieces[use.piece]

		-- Sips or bites, each a bit further back than the last.
		local bite, count = Common.round(t, plan.from, till, plan.count)
		local up = Ease.land(bite, 0, 0.32, 0.25) * (1 - Ease.ramp(bite, 0.68, 1))
		if bar and t > plan.from then
			sink = 0.5 * high * (count - 1 + Ease.ramp(bite, 0.5, 0.8)) / plan.count
		end
		local spot = Vector3.new(0, high * (if bar then 0.32 else 0.35) + sink, 0)
		-- A tin stays where it is, only turned a bit to the spoon.
		local spooning = 0
		if plan.spoon then
			spooning = Ease.ramp(t, plan.opened, plan.from)
			up = 0
		end
		-- A bite is torn off; a mouthful runs down.
		local tear = if plan.drink or plan.spoon then 0 else Ease.window(bite, 0.4, 0.47, 0.5, 0.62)
		local steep = if bar then 80 elseif shape.size.Y < 0.15 then 42 else 72 + 26 * count / plan.count
		local pour = if plan.drink then 5 * math.sin(math.clamp((bite - 0.33) / 0.35, 0, 1) * math.pi) else 0
		local tip = turned(6, 8 * side, 0):Lerp(turned(steep + pour, 0, 0), up)
		local rest = Vector3.new(0.24 * side, -0.52, -1) + fist
		local lips = CFrame.new(MOUTH) * turned(steep, 0, 0) * CFrame.new(0, -high - looks, 0) * spot
		local at = rest:Lerp(lips, up) + low + Vector3.new(0.03, -0.05, -0.05) * tear

		-- The hand that holds it gives way under the other one, and gets firm again.
		local work = Vector3.zero
		if plan.twist then
			local wrist = Ease.window(t, plan.twist - 0.05, plan.twist, plan.off - 0.08, plan.off)
			work = Vector3.new(0, 0, 5) * wrist
		elseif plan.pull then
			work = Vector3.new(-7, 0, 0)
				* Ease.window(t, plan.pull - 0.05, plan.crack - 0.02, plan.crack, plan.crack + 0.08)
		end
		local upright = CFrame.new(at)
			* tip
			* turned(work.X + 20 * spooning, work.Y, work.Z)
			* CFrame.new(-spot)
		local spin = 0

		-- The other hand opens it first.
		local top = upright * Vector3.new(0, high, 0)
		local away = if side == 1 then Common.AWAY else Common.AWAY_RIGHT
		-- The corner of the hand is enough, or it would cover what it does.
		local beside = Vector3.new(-0.15 * side, -0.07, 0.03)
		if use.opens == "tab" or use.opens == "opener" then
			beside *= 0.5 -- a small thing to get hold of
		elseif use.opens == "cap" then
			beside *= 0.75
		end
		local reach = Ease.land(t, -0.2, 0.2 - GRIP / 2, 0.4)
		local other: Vector3
		if use.piece and loose then
			local lid = loose.middle
			local touch = upright * stand * lid + beside
			other = away:Lerp(touch, reach)
			if use.opens == "cap" then
				-- Turn, let go, take hold again.
				local till_off = plan.off - 0.06
				local turns = Common.notches(t, plan.twist, till_off, TWISTS, 0.25)
				local each = (till_off - plan.twist) / TWISTS
				local mine = math.clamp((t - plan.twist) / each, 0, TWISTS)
				local wrist = if mine >= TWISTS then 0 else turns - math.floor(mine)
				local turn = about(lid, CFrame.Angles(0, -math.rad(150) * turns, 0))
				local off = Ease.land(t, plan.off - 0.06, plan.off + 0.06, 0.6)
				local gone = Ease.ramp(t, plan.off + 0.04, plan.off + 0.45)
				local push = Vector3.new(-0.05 * off, 0.11 * off, 0.01):Lerp(Common.AWAY - touch, gone)
				pieces[use.piece] = if gone < 1 then CFrame.new(push) * upright * turn else false
				other = away:Lerp(touch, reach) + push * Ease.ramp(t, 0.1, 0.2)
				-- The knuckles roll over the cap and come back a little higher.
				other += Vector3.new(0.05 * (wrist - 0.5), 0.018 * math.sin(wrist * math.pi), 0.05 * wrist) * Ease.window(
					t,
					0.1,
					plan.twist,
					plan.off - 0.1,
					plan.off
				)
			elseif use.opens == "tab" then
				-- The tab hinges at its front: up against its spring until the lid gives, then back down.
				local hinge = lid - Vector3.new(0, 0, loose.size.Z / 2)
				local pull = 0.3 * Ease.ramp(t, plan.pull, plan.crack - 0.02)
					+ 0.7 * Ease.land(t, plan.crack - 0.05, plan.crack + 0.05, 0.6)
					- 0.85 * Ease.ramp(t, plan.crack + 0.12, plan.crack + 0.28)
				pieces[use.piece] = upright * about(hinge, CFrame.Angles(math.rad(65 * pull), 0, 0))
				other = away:Lerp(touch + Vector3.new(0, 0.1 * pull, 0.05 * pull), reach)
					:Lerp(away, Ease.ramp(t, plan.crack + 0.18, plan.crack + 0.52))
				if plan.spoon then
					-- The whole lid comes off with it.
					local off = Ease.land(t, plan.crack - 0.03, plan.crack + 0.2, 0.3)
					local push = CFrame.new(Vector3.new(-0.24, 0.2, 0.06) * off)
						* about(
							upright * Vector3.new(0, high, 0),
							CFrame.Angles(math.rad(50 * off), 0, math.rad(30 * off))
						)
					local since = t - plan.crack - 0.24
					local function lift(what: CFrame): CFrame | false
						return if since > 0
							then fall(push * what, since, Vector3.new(-0.9, 0.4, 0.1))
							else push * what
					end
					pieces[use.piece] = lift(upright)
					local lidded = lift(upright * CFrame.new(0, high + 0.004, 0))
					if lidded and t > plan.crack - 0.02 then
						table.insert(bits, disc(lidded, shape.size.X * 0.44, "steel"))
					end
					other = away:Lerp(touch + Vector3.new(-0.24, 0.2, 0.06) * off, reach)
						:Lerp(away, Ease.ramp(t, plan.crack + 0.22, plan.crack + 0.5))
				end
			elseif use.opens == "wrap" then
				-- It holds for a moment, then it rips.
				local off = 0.12 * Ease.ramp(t, 0.24, plan.rip)
					+ 0.88 * Ease.land(t, plan.rip, plan.rip + 0.16, 0.4)
				local push = Vector3.new(-0.2, 0.26, 0.05) * off
				local base = upright * stand
				local open = plan.rip + 0.26
				pieces[use.piece] = if t < open
					then CFrame.new(push) * base
					else fall(CFrame.new(push) * base, t - open, Vector3.new(-0.9, 0.2, 0))
				other = away:Lerp(touch + push, reach):Lerp(away, Ease.ramp(t, open, open + 0.3))
			else
				-- It bites round the rim, bite by bite, while the tin turns under it.
				local working = Ease.window(t, 0.02, 0.3, plan.opened - 0.3, plan.opened)
				local bites = Common.notches(t, 0.35, plan.opened - 0.35, plan.bites, 0.3)
				local each = (plan.opened - 0.7) / plan.bites
				local mine = math.clamp((t - 0.35) / each, 0, plan.bites) % 1
				local bob = Ease.window(mine, 0, 0.3, 0.42, 1)
				spin = 1.15 * 2 * math.pi * bites / plan.bites
				local rim = upright * Vector3.new(shape.pieces.Item_Body.size.X / 2 - 0.02, high + 0.01, 0.04)
				local grab = rim + Vector3.new(0.06, 0.035 - 0.03 * bob, 0)
				other = away:Lerp(grab + OPENER, working)
				pieces[use.piece] = if t < plan.opened
					then CFrame.new(other - OPENER) * turned(-70, 60, 20 - 34 * bob) * CFrame.new(-lid)
					else false
			end
		else
			-- Only torn open.
			local rip = 0.1 * Ease.ramp(t, 0.24, plan.rip or 0.42)
				+ 0.9 * Ease.land(t, plan.rip or 0.42, (plan.rip or 0.42) + 0.13, 0.4)
			other = away:Lerp(top + beside + Vector3.new(-0.22, 0.12, 0) * rip, reach)
				:Lerp(away, Ease.ramp(t, 0.62, 1))
			local torn = t - (plan.rip or 0.42)
			if bar and use.inside and torn > 0 then
				-- The bar is pushed out of its wrapper, and the strip goes with the hand.
				local out = PUSHED * high * Ease.smooth(math.clamp(torn / 0.22, 0, 1))
				for i, wide in { 0.66, 0.74, 0.7 } do -- lumpy, not a plank
					local long = (PUSHED * high + 0.03) / 3
					table.insert(bits, {
						at = upright * stand * CFrame.new(
							shape.size.X / 2 + out - (i - 0.5) * long,
							shape.size.Y / 2,
							0.006 * (i % 2) - 0.022
						) * turned(0, 3 * (i - 2), 0),
						size = Vector3.new(
							long + 0.006,
							shape.size.Y * (0.62 + 0.08 * (i % 2)),
							shape.size.Z * wide
						),
						kind = use.inside,
						shade = 0.86 + 0.08 * (i % 3),
					})
				end
				local strip = fall(
					CFrame.new(other + Vector3.new(0.13, 0.13, -0.04)) * turned(0, 20, 35),
					math.max(0, torn - 0.2),
					Vector3.new(-0.7, 0.2, 0)
				)
				if strip then
					table.insert(bits, {
						at = strip,
						size = Vector3.new(0.19, 0.012, 0.1),
						kind = "black" :: Using.Cloth,
					})
				end
			end
		end
		-- Tipped up it would hang there alone: the fist comes round to its side.
		local flank = Vector3.new((shape.size.X / 2 + 0.07) * side, -0.04, 0.0)
		local hand = if plan.drink then (at - fist):Lerp(at + flank, math.clamp(up, 0, 1)) else at - fist
		if plan.spoon and t > (plan.crack or plan.opened - 0.3) then
			-- What's inside, and a spoon that goes from there to the mouth.
			local body = shape.pieces.Item_Body
			local wide = if body then body.size.X else 0.36
			local food: Using.Cloth = use.inside or "stew"
			table.insert(bits, disc(upright * CFrame.new(0, high + 0.001, 0), wide * 0.43, food))
			local eaten = Ease.window(bite, 0.34, 0.56, 0.72, 0.98)
			local stir = Vector3.new(0.03 * math.sin(bite * 40), 0, 0.03 * math.cos(bite * 40))
				* Ease.window(bite, 0.1, 0.16, 0.26, 0.32)
			local deep = 0.05 * Ease.window(bite, 0.06, 0.18, 0.28, 0.36)
			local bowl = (upright * Vector3.new(0, high + 0.05 - deep, 0) + stir):Lerp(MOUTH + low, eaten)
			local grip = bowl
				+ Vector3.new(-0.31 * side, 0.05, 0.05):Lerp(Vector3.new(-0.22 * side, -0.1, -0.06), eaten)
			local ends = Ease.ramp(t, plan.opened, plan.from) * (1 - Ease.ramp(t, till - 0.15, till + 0.1))
			local hold = other:Lerp(grip, ends)
			bowl += hold - grip
			other = hold
			if ends > 0 then
				local stem = CFrame.lookAt(hold, bowl)
				local long = (hold - bowl).Magnitude
				table.insert(bits, {
					at = stem * CFrame.new(0, 0, -long / 2),
					size = Vector3.new(0.022, 0.012, long),
					kind = "steel" :: Using.Cloth,
				})
				table.insert(bits, disc(stem * CFrame.new(0, 0, -long), 0.05, "steel"))
				if bite > 0.24 and bite < 0.7 then
					table.insert(bits, {
						at = stem * CFrame.new(0, 0.012, -long),
						size = Vector3.new(0.076, 0.022, 0.076),
						kind = food,
						round = true,
					})
				end
			end
		end
		return {
			bits = bits,
			item = upright * CFrame.Angles(0, spin, 0) * stand,
			right = if side == 1 then hand else other,
			left = if side == 1 then other else hand,
			pieces = pieces,
			-- The head goes back to drink and down to meet a spoonful.
			head = Vector3.new(math.rad(if plan.drink then 3.2 else -1) * up, 0, 0),
		}
	end,
} :: Common.Move

local PILL = Vector3.new(0.055, 0.03, 0.035)

-- One hand has the pack, the other keeps taking something out: pills, crackers.
Mouth.share = {
	plan = function(use: Using.Use, till: number): Common.Plan
		local pill = not use.takes and use.gives == nil
		local count = Common.fit(0, till, 1.35)
		local each = till / count
		local beats: { Common.Beat } = {}
		for i = 0, count - 1 do
			local start = i * each
			table.insert(beats, {
				at = start + 0.27 * each,
				sound = if pill then "pill_pop" else "wrapper_rustle",
				kick = if pill then Vector3.new(0.01, -0.035, -0.02) else Vector3.new(0, -0.02, 0),
			})
			table.insert(beats, {
				at = start + 0.66 * each,
				sound = if pill then "gulp" else `bite_{use.feel or "soft"}`,
				kick = Vector3.new(0, 0.015, 0),
			})
		end
		return { beats = beats, count = count, pill = pill }
	end,

	pose = function(
		plan: Common.Plan,
		use: Using.Use,
		t: number,
		till: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local pieces: { [string]: CFrame | false } = {}
		local flat = shape.size.Y < 0.2
		local bite, count = Common.round(t, 0, till, plan.count)
		local dip = Ease.land(bite, 0, 0.22, 0.4) * (1 - Ease.ramp(bite, 0.34, 0.55))
		local eat = Ease.ramp(bite, 0.36, 0.62) * (1 - Ease.ramp(bite, 0.76, 1))
		-- Pills are pressed through the foil, which holds and then gives.
		local press = 0.4 * Ease.window(bite, 0.2, 0.265, 0.27, 0.36)
			+ 0.6 * Ease.window(bite, 0.262, 0.28, 0.29, 0.36)
		-- A tall one sits lower, or the arm goes over it right across the view.
		local tall = math.max(0, shape.size.Y - 0.55)
		local left = Vector3.new(-0.22, -0.64 - 0.55 * tall, -1.22)
			+ low
			+ Vector3.new(0.03, 0.05, 0.05) * dip
		local spot = if flat
			then shape.size * Vector3.new(0, 0.5, 0)
			else Vector3.new(0, shape.size.Y * 0.35, 0)
		-- What lies flat is turned up to the eyes, and a bit toward the hand that comes.
		local item = CFrame.new(left + FIST_LEFT)
			* (if flat then turned(52, -14 - 6 * dip, 0) else turned(8, -12 - 6 * dip, 4 * dip))
			* CFrame.new(-spot)
		local taken = use.piece and shape.pieces[use.piece]
		local from = item * (if taken then taken.middle else Vector3.new(0, shape.size.Y, 0))
		local ready = Vector3.new(0.5, -0.8, -1.05) + low
		local over = from + Vector3.new(0.13, if taken then 0.02 else 0.08, 0.05)
		local right = ready
			:Lerp(over + Vector3.new(-0.03, -0.04, -0.03) * press, dip)
			:Lerp(MOUTH + Vector3.new(0.1, -0.08, 0.02), eat)
		local bits: { Common.Bit } = {}
		local given = nil
		local inHand = bite > 0.28 and bite < 0.7
		if use.piece and taken and use.takes then
			if bite > 0.26 then
				local held = CFrame.new(right - over) * item
				local turn = about(taken.middle, turned(-25 * eat, 0, 0))
				pieces[use.piece] = if bite < 0.68 then held * turn else false
			elseif count > 1 then
				pieces[use.piece] = if bite > 0.2 then item else false
			end
			if count == plan.count and bite >= 0.68 then
				pieces[use.piece] = false
			end
		elseif use.gives and inHand then
			-- It stands up out of the fist on its way to the mouth.
			given = {
				which = (count - 1) % #use.gives + 1,
				at = CFrame.new(right + Vector3.new(-0.1, 0.14, -0.04)) * turned(35 + 30 * eat, 70, 80),
			}
		elseif plan.pill and inHand then
			-- It lies on the back of the fist.
			local at = CFrame.new(Common.held(HandPose.RIGHT, right, -0.05) + Vector3.new(0, 0.14, 0.02))
				* turned(20, 30, 0)
			local kind: Using.Cloth = use.cloth or "tablet"
			table.insert(bits, { at = at, size = PILL, kind = kind })
		end
		-- An empty place in the foil for each one that's out.
		if plan.pill and taken then
			for i = 1, if bite > 0.28 then count else count - 1 do
				table.insert(bits, {
					at = item * CFrame.new(
						taken.middle + taken.size * Vector3.new(0.3 - 0.13 * i, 0.5, 0.28)
					) * CFrame.new(0, 0.002, 0),
					size = Vector3.new(0.06, 0.006, 0.045),
					kind = "black" :: Using.Cloth,
				})
			end
		end
		return {
			item = item,
			right = right,
			left = left,
			pieces = pieces,
			bits = bits,
			given = given,
			head = Vector3.new(math.rad(-1.2) * dip + math.rad(if plan.pill then 2.6 else 0.5) * eat, 0, 0),
		}
	end,
} :: Common.Move

return Mouth
