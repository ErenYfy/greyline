--!strict
-- Hand moves on the left forearm, which lies across the view.
local Common = require("./Common")
local Ease = require("../../Core/Ease")
local Using = require("../../Health/Using")
local Wrap = require("./Wrap")

local about, fall, lay, onLimb = Common.about, Common.fall, Common.lay, Common.limb
local turned = Common.turned
local FIST_LEFT = Common.FIST_LEFT

local Forearm = {}

local THICK = 0.01 -- of a layer of cloth
local SLEEVE = Wrap.SLEEVE
local loop = Wrap.loop

-- Out of its pouch, then round and round.
Forearm.wrap = {
	plan = function(use: Using.Use, till: number): Common.Plan
		local beats: { Common.Beat } = {}
		local opened = if use.pouch then 0.82 else 0.25
		if use.pouch then
			table.insert(beats, { at = 0.32, sound = "pouch_tear", kick = Vector3.new(0.05, 0.015, 0) })
		end
		table.insert(beats, {
			at = opened - 0.04,
			sound = if use.cloth == "foam" then "foam_bend" else nil,
			kick = Vector3.new(0, -0.03, -0.02),
		})
		return { beats = beats, opened = opened, turns = Wrap.plan(beats, opened, till, use.cloth, 2) }
	end,

	pose = function(
		plan: Common.Plan,
		use: Using.Use,
		t: number,
		_: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local pieces: { [string]: CFrame | false } = {}
		local roll = if use.piece then shape.pieces[use.piece] else nil
		local middle = if roll then roll.middle else Vector3.new(0, shape.size.Y / 2, 0)
		local size = if roll then roll.size else shape.size
		local now = Wrap.pose(plan.turns, plan.limb, size, use.cloth, t, low)
		local item = now.roll * CFrame.new(-middle)
		local right = now.right
		if now.gone and use.cloth then
			local name = use.piece or next(shape.pieces)
			if name then
				pieces[name] = false
			end
		end

		local over = if use.pouch or plan.limb ~= "leg" then 1 else Ease.ramp(t, -0.2, 0.2)
		local before = Vector3.new(-0.16, -0.62, -1.12) + low
		local head = Vector3.new(math.rad(-1.6), 0, 0)
		if use.pouch then
			-- Both hands in the middle: one keeps the pouch, the other pulls. It
			-- holds for a moment, then it tears.
			local strain = Ease.ramp(t, 0.12, 0.3)
			local rip = Ease.land(t, 0.3, 0.44, 0.4)
			local packed = CFrame.new(before + FIST_LEFT - Vector3.new(0.03, 0, 0) * (strain + rip))
				* turned(48, -20, -4 * strain)
				* CFrame.new(-shape.pieces[use.pouch].middle)
			local slip = Vector3.new(0.03, 0.01, 0) * strain + Vector3.new(0.31, 0.1, 0.04) * rip
			local first = CFrame.new(slip) * packed
			local go = Ease.land(t, 0.5, plan.opened - 0.04, 0.3)
			item = first:Lerp(item, math.min(go, 1))
			right = (first * middle + Vector3.new(0.15, -0.07, 0.06)):Lerp(right, go)
			over = Ease.ramp(t, 0.46, plan.opened - 0.08)
			pieces[use.pouch] = if t < 0.47
				then packed
				else fall(packed, t - 0.47, Vector3.new(-0.7, 0.3, 0.2))
			head *= over
		end
		local lying = lay(plan.limb, low, over, before)
		return {
			item = item,
			right = right,
			left = lying.left,
			leg = lying.leg,
			kneel = lying.kneel,
			pieces = pieces,
			bits = now.bits,
			from = lying.from,
			fromRight = Common.CLEAR,
			head = head,
		}
	end,
} :: Common.Move

-- A loop pushed over the hand onto the arm, pulled tight, then turned tighter
-- with its rod or its ratchet.
Forearm.strap = {
	plan = function(use: Using.Use, till: number): Common.Plan
		local beats: { Common.Beat } = {}
		local pull, wind, done = 0.72, 1.3, till - 0.4
		if till < 2.6 then
			pull, wind = 0.6, 1.05
		end
		local count = Common.fit(wind, done, if use.opens == "rod" then 0.42 else 0.3)
		local each = (done - wind) / count
		table.insert(beats, { at = 0.05, sound = "strap_slide" })
		table.insert(beats, { at = pull + 0.16, sound = "strap_pull", kick = Vector3.new(0.03, -0.06, 0.01) })
		for i = 0, count - 1 do
			table.insert(beats, {
				at = wind + (i + 0.55) * each,
				sound = if use.opens == "rod" then "rod_twist" else "ratchet",
				kick = Vector3.new(if i % 2 == 0 then 0.012 else -0.012, -0.014, 0),
			})
		end
		table.insert(beats, { at = done + 0.12, sound = "clip", kick = Vector3.new(0, -0.035, -0.02) })
		return { beats = beats, pull = pull, wind = wind, done = done, count = count }
	end,

	pose = function(
		plan: Common.Plan,
		use: Using.Use,
		t: number,
		_: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local pieces: { [string]: CFrame | false } = {}
		-- From beyond the hand, over it, up the arm.
		local slip = Ease.land(t, -0.05, plan.pull - 0.08, 0.2)
		local wiggle = math.sin(t * 17) * Ease.window(t, 0.1, 0.25, 0.45, plan.pull - 0.08)
		local _, axis = onLimb(plan.limb, -0.35 + 0.95 * slip, low)
		axis *= CFrame.Angles(math.rad(3 * wiggle), 0, math.rad(4 * wiggle))
		local tug = Ease.land(t, plan.pull, plan.pull + 0.2, 0.5)
		local turns = Common.notches(t, plan.wind, plan.done, plan.count, 0.2)
		local wide = Common.half(plan.limb)
			+ SLEEVE
			- 0.006
			+ 0.09 * (1 - math.min(tug, 1))
			- 0.012 * turns / plan.count
		local cloth: Using.Cloth = use.cloth or "black"
		local tip: Using.Cloth = use.tip or cloth
		local flat = if use.flat then shape.pieces[use.flat] else nil
		local sunk = if flat then flat.size.Y * 0.8 else 0
		if use.flat then
			pieces[use.flat] = false
		end
		local item = axis * CFrame.new(0, wide + THICK - sunk, 0)
		local bits = loop(axis, wide, if flat then flat.size.Z else 0.19, cloth)
		-- The loose end runs through the buckle and is pulled down, then laid round.
		local loose = 0.1 + 0.32 * tug
		local lies = Ease.ramp(t, plan.pull + 0.26, plan.wind - 0.05)
		local lift =
			math.rad(8 + 16 * Ease.window(t, plan.pull - 0.15, plan.pull, plan.pull + 0.22, plan.wind - 0.1))
		local start = axis * CFrame.new(0.16, wide + THICK * 1.6, 0) * CFrame.Angles(0, 0, lift * (1 - lies))
		local left_ = loose * (1 - lies) + 0.05 * lies
		table.insert(bits, {
			at = start * CFrame.new(left_ / 2, 0, 0),
			size = Vector3.new(left_, THICK, 0.15),
			kind = cloth,
		})
		if lies < 0.9 then
			table.insert(bits, {
				at = start * CFrame.new(left_ + 0.04, 0, 0),
				size = Vector3.new(0.09, THICK * 1.1, 0.152),
				kind = tip,
			})
		end

		local tool = shape.pieces[use.piece :: string]
		local top = item * (tool.middle + Vector3.new(0, tool.size.Y / 2, 0))
		-- Pushing the loop, then at the end of the strap, then at the tool.
		local clear = Vector3.new(0.1, -0.04, 0.06)
		local pushing = axis * Vector3.new(0.12, wide + 0.05, -0.12) + clear
		local pulling = start * Vector3.new(left_ + 0.02, 0.03, 0) + clear
		local working = top + axis.UpVector * 0.03 + clear
		if use.opens == "rod" then
			-- Half a turn, take hold again, half a turn.
			local angle = -turns * math.pi
			pieces[use.piece :: string] = item * about(tool.middle, CFrame.Angles(0, angle, 0))
			local reach = tool.size.X * 0.27
			local mine = turns - math.floor(math.min(turns, plan.count - 0.001))
			local at = math.rad(60) - math.pi * mine
			local swing = Ease.window(t, plan.wind - 0.12, plan.wind, plan.done, plan.done + 0.1)
			working += item:VectorToWorldSpace(Vector3.new(math.cos(at), 0, math.sin(at))) * reach * swing
			working += axis.UpVector * 0.05 * math.sin(mine * math.pi) * 0.4
		else
			-- The lever goes up easily and down a click tighter.
			local mine = math.clamp((t - plan.wind) / (plan.done - plan.wind), 0, 0.9999) * plan.count % 1
			local pump = Ease.window(mine, 0.02, 0.36, 0.42, 0.66) * (if t > plan.wind then 1 else 0)
			local grip = tool.middle + Vector3.new(tool.size.X / 2, 0, 0)
			local lever = item
				* about(
					tool.middle - Vector3.new(tool.size.X / 2, 0, 0),
					CFrame.Angles(0, 0, math.rad(48 * pump))
				)
			pieces[use.piece :: string] = lever
			working += lever * grip - item * grip
		end
		-- Pressed home at the end.
		local clip = Ease.land(t, plan.done + 0.04, plan.done + 0.14, 0.4)
			- Ease.ramp(t, plan.done + 0.24, plan.done + 0.4)
		working -= axis.UpVector * 0.04 * clip
		local right = pushing
			:Lerp(pulling, Ease.ramp(t, plan.pull - 0.18, plan.pull - 0.03))
			:Lerp(working, Ease.ramp(t, plan.pull + 0.32, plan.wind - 0.06))
		local lying = lay(plan.limb, low, 1, low)
		return {
			item = item,
			right = right,
			left = lying.left,
			leg = lying.leg,
			kneel = lying.kneel,
			pieces = pieces,
			bits = bits,
			from = lying.from,
			fromRight = Common.CLEAR,
			head = Vector3.new(math.rad(-1.6), 0, 0),
		}
	end,
} :: Common.Move

local SPOTS = { -1, 0.93, 0 } -- of half its length, one after the other
local POCKET = Vector3.new(0.62, -1.15, -0.95) -- where the hand gets a roll from, out of view

-- Laid along the limb and pressed into shape, place by place, then tied on.
Forearm.splint = {
	plan = function(use: Using.Use, till: number): Common.Plan
		local roll = if use.gives then Wrap.ROLLS[use.gives[1]] else nil
		local shaped = if roll then 0.6 + 0.3 * (till - 0.6) else till - 0.1
		local count = Common.fit(0.6, shaped, 0.7)
		local each = (shaped - 0.6) / count
		local beats: { Common.Beat } = {
			{ at = 0.38, sound = "splint_lay", kick = Vector3.new(0, -0.05, -0.03) },
		}
		for i = 0, count - 1 do
			table.insert(beats, {
				at = 0.6 + (i + 0.5) * each,
				sound = "splint_bend",
				kick = Vector3.new(0.01, -0.045, -0.03),
			})
		end
		local turns = if roll then Wrap.plan(beats, shaped + 0.75, till, roll.cloth, 2) else nil
		return { beats = beats, count = count, shaped = shaped, roll = roll, turns = turns }
	end,

	pose = function(
		plan: Common.Plan,
		_: Using.Use,
		t: number,
		_: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local on = onLimb(plan.limb, 0.52, low)
		local down = Ease.land(t, -0.1, 0.4, 0.4)
		local item = (CFrame.new(0.3, 0.3, 0.2) * on * CFrame.Angles(math.rad(-30), 0, 0)):Lerp(
			on,
			math.min(down, 1)
		)
		local press, count = Common.round(t, 0.6, plan.shaped, plan.count)
		local half = shape.size.Z / 2 * 0.8
		local here = SPOTS[(count - 1) % 3 + 1] * half
		local before = if count == 1 then 0 else SPOTS[(count - 2) % 3 + 1] * half
		local go = Ease.ramp(press, 0, 0.38)
		-- Lifted across, put down, then leaned on.
		local lift = 0.16 * math.sin(math.pi * go)
		local lean = 0.035 * (Ease.land(press, 0.4, 0.52, 0.3) - Ease.ramp(press, 0.82, 1))
		if t < 0.6 or t > plan.shaped then
			lift, lean = 0, 0
		end
		local right = item
				* Vector3.new(0.04, shape.size.Y + 0.03 + lift - lean, before + (here - before) * go)
			+ Vector3.new(0.09, -0.03, 0.05)
		-- The far end gives a little under the hand.
		local bend = math.rad(-5) * lean / 0.035 * (here / half)
		local bits: { Common.Bit }? = nil
		local given = nil
		if plan.turns then
			local now =
				Wrap.pose(plan.turns, plan.limb, plan.roll.size, plan.roll.cloth, t, low, shape.size.Y * 0.8)
			bits = now.bits
			-- Down for the roll and back with it.
			local away = Ease.ramp(t, plan.shaped, plan.shaped + 0.34)
			local onto = Ease.ramp(t, plan.shaped + 0.4, plan.turns.opened)
			local at, hand = Wrap.carried(now, POCKET + low, turned(20, 30, 0), onto)
			right = right:Lerp(hand, away)
			if away >= 1 and not now.gone then
				given = { which = 1, at = at }
			end
		end
		local lying = lay(plan.limb, low, 1, low)
		return {
			item = item * CFrame.Angles(bend, 0, 0),
			right = right,
			left = lying.left,
			leg = lying.leg,
			kneel = lying.kneel,
			pieces = {},
			bits = bits,
			given = given,
			from = lying.from,
			fromRight = Common.CLEAR,
			head = Vector3.new(math.rad(-1.4) - lean * 0.2, 0, 0),
		}
	end,
} :: Common.Move

-- Held over the arm for a moment, driven in, kept there, pulled out.
Forearm.inject = {
	plan = function(_: Using.Use, till: number): Common.Plan
		local hit = math.min(0.62, till * 0.42)
		local out = till - 0.4
		return {
			beats = {
				{ at = hit - 0.34, sound = "injector_cap", kick = Vector3.new(0.015, 0.01, 0) },
				{ at = hit, sound = "injector_hit", kick = Vector3.new(0.02, -0.07, -0.05) },
				{ at = out, sound = "cloth_press", kick = Vector3.new(0, 0.02, 0) },
			},
			hit = hit,
			out = out,
		}
	end,

	pose = function(
		plan: Common.Plan,
		_: Using.Use,
		t: number,
		till: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local on = onLimb(plan.limb, 0.5, low)
		local half = shape.size.X / 2
		local middle = Vector3.new(0, shape.size.Y / 2, 0)
		local into = on * CFrame.Angles(0, math.rad(-20), 0) * CFrame.Angles(0, 0, math.rad(-105))
		-- Two come in a pack. Seen from here the second lies behind the one that's used,
		-- with its green end ahead.
		local pair = CFrame.Angles(math.rad(90), 0, 0) * CFrame.Angles(0, math.pi, 0)
		local hover = Ease.ramp(t, -0.1, plan.hit - 0.2)
		local back = Ease.ramp(t, plan.hit - 0.2, plan.hit - 0.07)
		local jab = Ease.land(t, plan.hit - 0.07, plan.hit, 0.15)
		local out = Ease.ramp(t, plan.out, plan.out + 0.14)
		local away = Ease.ramp(t, plan.out + 0.12, till)
		local off = (0.36 - 0.18 * hover + 0.06 * back) * (1 - jab) + 0.22 * out
		-- It takes a moment to empty; the fist shakes a little with holding on.
		local held = Ease.window(t, plan.hit, plan.hit + 0.1, plan.out - 0.05, plan.out)
		local shiver = Vector3.new(math.sin(t * 61), math.cos(t * 53), 0) * 0.0022 * held
		local way = into.RightVector -- of the needle
		local centre = into.Position - way * (half + off) + shiver + Vector3.new(0.3, -0.12, 0.1) * away
		local item = into.Rotation + centre
		local lying = lay(plan.limb, low, 1, low)
		return {
			item = item * pair * CFrame.new(-middle),
			right = centre - way * 0.08 + Vector3.new(0.1, 0, 0.06),
			left = lying.left,
			leg = lying.leg,
			kneel = lying.kneel,
			pieces = {},
			from = lying.from,
			fromRight = Common.CLEAR,
			head = Vector3.new(math.rad(-1.4), 0, 0),
		}
	end,
} :: Common.Move

local STITCH = 1.15 -- seconds each one takes
local MOST = 10 -- of them
local SEAM = 0.36 -- how long the row gets
local FETCH = 1 -- seconds for a new needle halfway
local BESIDE = CFrame.new(0.5, -0.86, -1.32) * turned(40, -12, 0) -- where the open case lies

-- The case opens on the forearm and a needle comes out of it. Then the case lies
-- beside, the limb is stitched, one stitch after the other, the thread is cut
-- and a bandage goes over it. How far it is shows all the time.
Forearm.sew = {
	plan = function(use: Using.Use, till: number): Common.Plan
		local roll = Wrap.ROLLS[if use.gives then use.gives[1] else "bandage"]
		local from, cut = 2.25, till - 3.2
		local count = math.min(MOST, Common.fit(from, cut, STITCH))
		local again = if count >= 8 then count // 2 else 0 -- stitches before the new needle
		local each = (cut - from - (if again > 0 then FETCH else 0)) / count
		local beats: { Common.Beat } = {
			{ at = 0.3, sound = "zip", kick = Vector3.new(0.02, 0.01, 0) },
			{ at = 1.18, sound = "pouch_tear", kick = Vector3.new(0.03, 0.02, 0) },
			{ at = cut + 0.12, sound = "snip", kick = Vector3.new(0, -0.02, 0) },
		}
		if again > 0 then
			table.insert(
				beats,
				{ at = from + again * each + 0.45, sound = "pouch_tear", kick = Vector3.new(0.02, 0.01, 0) }
			)
		end
		local starts = {}
		for i = 0, count - 1 do
			local start = from + i * each + (if again > 0 and i >= again then FETCH else 0)
			table.insert(starts, start)
			table.insert(
				beats,
				{ at = start + 0.15 * each, sound = "needle", kick = Vector3.new(0.01, -0.018, -0.01) }
			)
			table.insert(
				beats,
				{ at = start + 0.59 * each, sound = "thread_pull", kick = Vector3.new(0.005, 0.03, 0) }
			)
		end
		local turns = Wrap.plan(beats, cut + 1.05, till, roll.cloth, 2)
		return {
			beats = beats,
			starts = starts,
			each = each,
			cut = cut,
			again = if again > 0 then from + again * each else math.huge,
			roll = roll,
			turns = turns,
		}
	end,

	pose = function(
		plan: Common.Plan,
		use: Using.Use,
		t: number,
		_: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local pieces: { [string]: CFrame | false } = {}
		local bits: { Common.Bit } = {}
		-- First it lies on the arm, turned to the eyes; then the arm lowers it out
		-- of the way and comes back for the needle.
		local gone = Ease.ramp(t, 1.45, 1.8)
		local over = Ease.ramp(t, 1.8, 2.15)
		local trayHand, traySide, top = Common.tray(low, Vector3.new(-0.05, 0.02, 0), gone)
		local shown = CFrame.new(top.Position + Vector3.new(0.03, 0.12, 0.02)) * turned(46, -4, 0)
		local item = shown:Lerp(BESIDE + low, Ease.ramp(t, 1.8, 2.2))

		-- A needle in its packet: taken out, torn open.
		local packs = if use.piece then shape.pieces[use.piece] else nil
		local spot = if packs then packs.middle else Vector3.new(shape.size.X * 0.2, shape.size.Y, 0)
		local reach = Ease.land(t, 0.35, 0.72, 0.3)
		local lifted = Ease.ramp(t, 0.8, 1.1)
		local ready = Vector3.new(0.62, -0.72, -1.05) + low
		local take = shown * spot + Vector3.new(0.05, -0.02, 0.01)
		local held = Vector3.new(0.42, -0.42, -1) + low
		local right = ready:Lerp(take, reach):Lerp(held, lifted)
		if use.piece and packs then
			local with = CFrame.new(right - take) * shown
			pieces[use.piece] = if t < 0.76
				then nil :: any
				elseif t < 1.2 then with
				else fall(with, t - 1.2, Vector3.new(0.5, 0.2, 0.1))
		end

		local lying = lay(plan.limb, low, over, trayHand)

		-- The row: a clean strip, the seam in it and the stitches so far.
		local on = lying.by * onLimb(plan.limb, 0.56, low)
		local skin = SLEEVE + 0.004
		local sewing = 1
		for i, start in plan.starts do
			if t >= start then
				sewing = i
			end
		end
		local count = #plan.starts
		local function place(i: number): number
			return SEAM * (0.5 - (i - 0.5) / count)
		end
		if over > 0 and not (t > plan.turns.opened + 2 * plan.turns.each) then
			table.insert(bits, {
				at = on * CFrame.new(0, skin, 0),
				size = Vector3.new(0.2, 0.008, 0.46),
				kind = "gauze" :: Using.Cloth,
			})
			table.insert(bits, {
				at = on * CFrame.new(0, skin + 0.004, 0),
				size = Vector3.new(0.009, 0.004, SEAM + 0.03),
				kind = "tan" :: Using.Cloth,
			})
			for i = 1, count do
				if t > plan.starts[i] + 0.62 * plan.each then
					table.insert(bits, {
						at = on * CFrame.new(0, skin + 0.007, place(i)) * CFrame.Angles(0, math.rad(12), 0),
						size = Vector3.new(0.075, 0.005, 0.012),
						kind = "thread" :: Using.Cloth,
					})
				end
			end
		end

		if t >= 1.45 and t < plan.cut + 0.3 then
			-- Through, up until it's tight, and on to the next place.
			local mine = math.clamp((t - plan.starts[sewing]) / plan.each, 0, 1)
			local along = place(math.min(count, sewing + Ease.ramp(mine, 0.72, 1)))
			local pull = Ease.land(mine, 0.24, 0.56, 0.35) * (1 - Ease.ramp(mine, 0.72, 1))
			local push = 0.07 * math.cos(Ease.land(mine, 0.02, 0.2, 0.2) * math.pi)
			local needle = on * Vector3.new(push + 0.1 * pull, skin + 0.02 + 0.34 * pull, along - 0.05 * pull)
			local tool = needle + Vector3.new(0.15, -0.11, 0.1)
			-- To the case and back for the second needle, and to cut the thread.
			local since = t - plan.again
			local fetch = Ease.window(since, 0, 0.32, 0.55, FETCH)
			local inside = item * Vector3.new(0, shape.size.Y, 0) + Vector3.new(0.06, 0.06, 0.05)
			local begin = Ease.ramp(t, 1.55, plan.starts[1])
			right = held:Lerp(tool, begin):Lerp(inside, fetch)
			local tip = right - Vector3.new(0.15, -0.11, 0.1)
			table.insert(bits, {
				at = CFrame.lookAt(tip:Lerp(right, 0.4), tip),
				size = Vector3.new(0.016, 0.016, 0.24),
				kind = "steel" :: Using.Cloth,
			})
			local seam = on * Vector3.new(0.02, skin + 0.008, place(sewing))
			local length = (tip - seam).Magnitude
			if length > 0.03 and begin >= 1 and fetch < 0.02 and t < plan.cut + 0.12 then
				table.insert(bits, {
					at = CFrame.lookAt(seam:Lerp(tip, 0.5), tip),
					size = Vector3.new(0.007, 0.007, length),
					kind = "thread" :: Using.Cloth,
				})
			end
		end

		-- The bandage over it.
		local given = nil
		if t >= plan.cut + 0.3 then
			local now = Wrap.pose(plan.turns, plan.limb, plan.roll.size, plan.roll.cloth, t, low)
			for _, bit in now.bits do
				table.insert(bits, bit)
			end
			local last = on * Vector3.new(-0.07, skin + 0.02, place(count)) + Vector3.new(0.15, -0.11, 0.1)
			local inside = item * Vector3.new(0, shape.size.Y, 0) + Vector3.new(0.08, 0.02, 0.05)
			local onto = Ease.ramp(t, plan.cut + 0.66, plan.turns.opened)
			local at, hand = Wrap.carried(now, inside, turned(20, 30, 0), onto)
			right = last:Lerp(hand, Ease.ramp(t, plan.cut + 0.3, plan.cut + 0.62))
			if t > plan.cut + 0.62 and not now.gone then
				given = { which = 1, at = at }
			end
		end

		local tray = t < 1.8
		return {
			item = item,
			right = right,
			left = if tray then trayHand else lying.left,
			leg = if tray then nil else lying.leg,
			kneel = if tray then nil else lying.kneel,
			pieces = pieces,
			bits = bits,
			given = given,
			from = if tray then traySide else lying.from,
			fromRight = Common.CLEAR,
			head = Vector3.new(math.rad(-2), 0, 0),
		}
	end,
} :: Common.Move

return Forearm
