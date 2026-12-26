--!strict
-- Hand moves on the left forearm, which lies across the view.
local Common = require("./Common")
local Ease = require("../../Core/Ease")
local Using = require("../../Health/Using")

local about, across, fall, forearm = Common.about, Common.across, Common.fall, Common.forearm
local turned = Common.turned
local FIST_LEFT, HALF, LYING = Common.FIST_LEFT, Common.HALF, Common.LYING

local Forearm = {}

local THICK = 0.01 -- of a layer of cloth
local SLEEVE = 0.022 -- how far the folds of a sleeve stand out from the arm

-- A box of cloth around the arm. `wide` is half of it.
local function loop(axis: CFrame, wide: number, length: number, kind: Using.Cloth): { Common.Bit }
	local bits: { Common.Bit } = {}
	for i = 0, 3 do
		table.insert(bits, {
			at = axis * CFrame.Angles(0, 0, i * math.pi / 2) * CFrame.new(0, wide + THICK / 2, 0),
			size = Vector3.new(2 * wide + 2 * THICK, THICK, length),
			kind = kind,
		})
	end
	return bits
end

local SEEN = 0.68 -- share of a turn on the side one sees
local BACK = 200 -- degrees at which the roll goes behind the arm

-- Out of its pouch, then round and round the arm: slowly over the front, pulled
-- tight at the top, quickly behind.
Forearm.wrap = {
	plan = function(use: Using.Use, till: number): Common.Plan
		local beats: { Common.Beat } = {}
		local opened = if use.pouch then 0.82 else 0.25
		local pressed = till - 0.34
		local turns = math.max(2, Common.fit(opened, pressed - 0.05, 0.62))
		local each = (pressed - 0.05 - opened) / turns
		if use.pouch then
			table.insert(beats, { at = 0.32, sound = "pouch_tear", kick = Vector3.new(0.05, 0.015, 0) })
		end
		local foam = use.cloth == "foam"
		table.insert(beats, {
			at = opened - 0.04,
			sound = if foam then "foam_bend" else nil,
			kick = Vector3.new(0, -0.03, -0.02),
		})
		for i = 0, turns - 1 do
			local start = opened + i * each
			table.insert(
				beats,
				{ at = start + 0.05 * each, sound = if foam then "foam_bend" else "cloth_wrap" }
			)
			-- Pulled tight: the arm is taken along.
			table.insert(beats, { at = start + SEEN * each * 0.86, kick = Vector3.new(0.01, 0.035, 0.01) })
		end
		table.insert(
			beats,
			{ at = pressed + 0.1, sound = "cloth_press", kick = Vector3.new(0, -0.04, -0.03) }
		)
		return { beats = beats, opened = opened, pressed = pressed, turns = turns, each = each }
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
		local roll = if use.piece then shape.pieces[use.piece] else nil
		local middle = if roll then roll.middle else Vector3.new(0, shape.size.Y / 2, 0)
		local size = if roll then roll.size else shape.size
		-- A roll turns around its longest side, which lies along the arm.
		local long = math.max(size.X, size.Y, size.Z)
		local along = if size.X == long
			then CFrame.Angles(0, math.rad(90), 0)
			elseif size.Y == long then CFrame.Angles(math.rad(90), 0, 0)
			else CFrame.new()
		-- It gets thinner with every turn.
		local done = math.clamp((t - plan.opened) / plan.each, 0, plan.turns)
		local thick = (size.X + size.Y + size.Z - long) / 4
		local _, axis = forearm(0.56, low)

		-- Where on its way round it is, in degrees from the lower edge of the arm.
		local part = if done >= plan.turns then 0 else done % 1
		local turn = if part < SEEN
			then 12 + (BACK - 12) * (0.1 * part / SEEN + 0.9 * Ease.ramp(part, 0.02, SEEN * 0.86))
			else BACK + (372 - BACK) * Ease.ramp(part, SEEN, 1)
		local angle = math.rad(turn)
		local count = math.floor(done)
		local out = Vector3.new(math.cos(angle), math.sin(angle), 0)
		-- A stiff splint lies nearly turn on turn, a soft bandage walks up the arm.
		local foam = use.cloth == "foam"
		local step = if foam then 0.03 else 0.09
		local slide = Vector3.new(0, 0, -0.09 + step * done)
		-- Around a square arm the way round is nearly square too.
		local far = (HALF / math.max(math.abs(out.X), math.abs(out.Y))) * 0.6 + HALF * 1.2 * 0.4
		local wide = 1.06 + 0.04 * count
		local centre = axis * (out * (far * wide + thick) + slide)
		local rolled = (axis.Rotation * CFrame.Angles(0, 0, angle * 2.5 + count * 5) * along) + centre
		local item = rolled * CFrame.new(-middle)
		local right = axis * (out * (far * wide + thick * 1.6 + 0.05) + slide)
			+ Vector3.new(0.09, -0.05, 0.05)

		-- What's round the arm already, and the strip under the roll.
		local length = long * 0.9
		if use.cloth and t > plan.opened - 0.02 then
			for i = 1, count do
				-- Never quite straight, so each turn shows its own edge.
				local askew = math.rad(if i % 2 == 0 then -4.5 else 5.5) * (if foam then 0.25 else 1)
				local at = axis * CFrame.new(0, 0, -0.09 + step * (i - 0.5)) * CFrame.Angles(0, askew, 0)
				for _, bit in loop(at, HALF + SLEEVE - 0.004 + 0.005 * i, length, use.cloth) do
					bit.shade = if i % 2 == 0 then 1 elseif foam then 0.94 else 0.88 -- the turns tell apart
					table.insert(bits, bit)
				end
			end
			if part > 0 then
				-- X goes down across the arm; the roll comes from there.
				local edge = HALF + SLEEVE + 0.001 + 0.005 * count
				local reached = if turn < BACK - 20 then math.clamp(out.X * far * 1.4, -edge, edge) else -edge
				if edge - reached > 0.02 then
					table.insert(bits, {
						at = axis * CFrame.new((edge + reached) / 2, edge + THICK / 2, slide.Z),
						size = Vector3.new(edge - reached, THICK, length),
						kind = use.cloth,
					})
				end
			end
		end

		-- The flat hand presses it down at the end, and the rest of the roll is on the arm.
		local onto = Ease.ramp(t, plan.pressed - 0.1, plan.pressed) - 0
		local down = Ease.land(t, plan.pressed, plan.pressed + 0.1, 0.4)
			- Ease.ramp(t, plan.pressed + 0.2, plan.pressed + 0.34)
		if onto > 0 then
			local front = axis * Vector3.new(0.02, HALF + 0.13 - 0.1 * down, 0.05)
				+ Vector3.new(0.08, -0.03, 0.04)
			right = right:Lerp(front, onto)
			if use.cloth then
				local name = use.piece or next(shape.pieces)
				if name then
					pieces[name] = false
				end
			end
		end

		local left = LYING + low
		local over = 1
		local head = Vector3.new(math.rad(-1.6), 0, 0)
		if use.pouch then
			-- Both hands in the middle: one keeps the pouch, the other pulls. It
			-- holds for a moment, then it tears.
			local before = Vector3.new(-0.16, -0.62, -1.12) + low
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
			left = before:Lerp(left, over)
			pieces[use.pouch] = if t < 0.47
				then packed
				else fall(packed, t - 0.47, Vector3.new(-0.7, 0.3, 0.2))
			head *= over
		end
		return {
			item = item,
			right = right,
			left = left,
			pieces = pieces,
			bits = bits,
			from = across(low, over),
			fromRight = Common.CLEAR,
			head = head,
		}
	end,
} :: Common.Move

local SNUG = HALF + SLEEVE - 0.006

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
		local _, axis = forearm(-0.35 + 0.95 * slip, low)
		axis *= CFrame.Angles(math.rad(3 * wiggle), 0, math.rad(4 * wiggle))
		local tug = Ease.land(t, plan.pull, plan.pull + 0.2, 0.5)
		local turns = Common.notches(t, plan.wind, plan.done, plan.count, 0.2)
		local wide = SNUG + 0.09 * (1 - math.min(tug, 1)) - 0.012 * turns / plan.count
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
		return {
			item = item,
			right = right,
			left = LYING + low,
			pieces = pieces,
			bits = bits,
			from = across(low, 1),
			fromRight = Common.CLEAR,
			head = Vector3.new(math.rad(-1.6), 0, 0),
		}
	end,
} :: Common.Move

local SPOTS = { -1, 0.93, 0 } -- of half its length, one after the other

-- Laid along the arm and pressed into shape, place by place.
Forearm.splint = {
	plan = function(_: Using.Use, till: number): Common.Plan
		local count = Common.fit(0.6, till - 0.1, 0.75)
		local each = (till - 0.1 - 0.6) / count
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
		return { beats = beats, count = count }
	end,

	pose = function(
		plan: Common.Plan,
		_: Using.Use,
		t: number,
		till: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local on = forearm(0.52, low)
		local lay = Ease.land(t, -0.1, 0.4, 0.4)
		local item = (CFrame.new(0.3, 0.3, 0.2) * on * CFrame.Angles(math.rad(-30), 0, 0)):Lerp(
			on,
			math.min(lay, 1)
		)
		local press, count = Common.round(t, 0.6, till - 0.1, plan.count)
		local half = shape.size.Z / 2 * 0.8
		local here = SPOTS[(count - 1) % 3 + 1] * half
		local before = if count == 1 then 0 else SPOTS[(count - 2) % 3 + 1] * half
		local go = Ease.ramp(press, 0, 0.38)
		-- Lifted across, put down, then leaned on.
		local lift = 0.16 * math.sin(math.pi * go)
		local lean = 0.035 * (Ease.land(press, 0.4, 0.52, 0.3) - Ease.ramp(press, 0.82, 1))
		if t < 0.6 then
			lift, lean = 0, 0
		end
		local right = item
			* Vector3.new(0.04, shape.size.Y + 0.03 + lift - lean, before + (here - before) * go)
		-- The far end gives a little under the hand.
		local bend = math.rad(-5) * lean / 0.035 * (here / half)
		return {
			item = item * CFrame.Angles(bend, 0, 0),
			right = right + Vector3.new(0.09, -0.03, 0.05),
			left = LYING + low,
			pieces = {},
			from = across(low, 1),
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
		local on = forearm(0.5, low)
		local half = shape.size.X / 2
		local middle = Vector3.new(0, shape.size.Y / 2, 0)
		local into = on * CFrame.Angles(0, math.rad(-20), 0) * CFrame.Angles(0, 0, math.rad(-105))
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
		return {
			item = item * CFrame.new(-middle),
			right = centre - way * 0.08 + Vector3.new(0.1, 0, 0.06),
			left = LYING + low,
			pieces = {},
			from = across(low, 1),
			fromRight = Common.CLEAR,
			head = Vector3.new(math.rad(-1.4), 0, 0),
		}
	end,
} :: Common.Move

local STITCH = 1.15 -- seconds each one takes
local PACKS = 4.5 -- seconds until the next needle

-- The open case lies in front and the left forearm is stitched up.
Forearm.sew = {
	plan = function(_: Using.Use, till: number): Common.Plan
		local beats: { Common.Beat } = {}
		local packs = Common.fit(0, till, PACKS)
		local pack = till / packs
		for i = 0, packs - 1 do
			table.insert(
				beats,
				{ at = i * pack + 0.06 * pack, sound = "pouch_tear", kick = Vector3.new(0.02, 0.01, 0) }
			)
		end
		local at = 0
		while (at + 1) * STITCH < till do
			local start = at * STITCH
			-- Not while the hand is at the case.
			local round = start / pack % 1
			if round > 0.12 or at == 0 then
				table.insert(
					beats,
					{ at = start + 0.17, sound = "needle", kick = Vector3.new(0.01, -0.018, -0.01) }
				)
				table.insert(
					beats,
					{ at = start + 0.68, sound = "thread_pull", kick = Vector3.new(0.005, 0.03, 0) }
				)
			end
			at += 1
		end
		table.insert(beats, { at = till - 0.25, sound = "snip", kick = Vector3.new(0, -0.02, 0) })
		return { beats = beats, packs = packs }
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
		local item = CFrame.new(Vector3.new(0.5, -0.86, -1.32) + low) * turned(40, -12, 0)
		local on = forearm(0.56, low)
		local round, count = Common.round(t, 0, till, plan.packs)
		-- A new needle, then through, up until it's tight, and again a bit further.
		local fetch = if count == 1
			then 1 - Ease.ramp(round, 0.09, 0.18)
			else Ease.window(round, 0, 0.08, 0.11, 0.2)
		local stitch = t / STITCH
		local mine, number = stitch % 1, math.floor(stitch)
		local function place(n: number): number
			return -0.16 * math.cos(n * 0.6)
		end
		local along = place(number + Ease.ramp(mine, 0.72, 1))
		local pull = Ease.land(mine, 0.26, 0.58, 0.35) * (1 - Ease.ramp(mine, 0.7, 1))
		local push = 0.08 * math.cos(Ease.land(mine, 0.02, 0.2, 0.2) * math.pi)
		local needle = on * Vector3.new(push + 0.12 * pull, 0.02 + 0.24 * pull, along)
		local sewing = needle + Vector3.new(0.08, -0.02, 0.05)
		local inside = item * Vector3.new(0, shape.size.Y, 0) + Vector3.new(0.04, 0.04, 0.05)
		if use.piece and (count > 1 or round > 0.07) then
			pieces[use.piece] = false -- used up
		end
		-- The stitches so far, and the thread that runs from the last one to the fingers.
		-- They go into a dressing that lies on the arm.
		local bits: { Common.Bit } = {
			{
				at = on * CFrame.new(0, SLEEVE + 0.004, 0),
				size = Vector3.new(0.27, 0.008, 0.46),
				kind = "gauze",
			},
		}
		for i = math.max(0, number - 5), number - 1 do
			table.insert(bits, {
				at = on * CFrame.new(0, SLEEVE + 0.008, place(i)) * CFrame.Angles(0, math.rad(12), 0),
				size = Vector3.new(0.06, 0.004, 0.007),
				kind = "thread" :: Using.Cloth,
			})
		end
		local seam = on * Vector3.new(0.03, SLEEVE + 0.008, along)
		local length = (needle - seam).Magnitude
		if length > 0.03 and fetch < 0.05 then
			table.insert(bits, {
				at = CFrame.lookAt(seam:Lerp(needle, 0.5), needle),
				size = Vector3.new(0.006, 0.006, length),
				kind = "thread" :: Using.Cloth,
			})
		end
		return {
			item = item,
			right = sewing:Lerp(inside, fetch),
			left = LYING + low,
			pieces = pieces,
			bits = bits,
			from = across(low, 1),
			fromRight = Common.CLEAR,
			head = Vector3.new(math.rad(-2), math.rad(-1.5) * fetch, 0),
		}
	end,
} :: Common.Move

return Forearm
