--!strict
-- Hand moves with something that stays where it is: a bag in the hand, a tool
-- that is set down, a camera at the eyes.
local Common = require("./Common")
local Ease = require("../../Core/Ease")
local Using = require("../../Health/Using")
local Wrap = require("./Wrap")

local turned = Common.turned

local Things = {}

Things.CLICKS = { 0.45, 0.8 } -- shares of the time at which a picture is taken

-- Into a bag the forearm comes from the right, so the bag stays in sight, and so
-- far back that the open end of the sleeve is out of the picture.
local ELBOW = Vector3.new(0.86, -0.32, 0.7) -- from the hand
local LEVEL = ELBOW + Vector3.new(0.15, -0.7, 0.62) -- and the shoulder

-- The mouth of the bag, dark, as far as it's unzipped.
local function mouth(shape: Common.Shape, item: CFrame, high: number, open: number): { Common.Bit }
	local body: { middle: Vector3, size: Vector3 }? = nil
	for _, piece in shape.pieces do
		if
			body == nil
			or piece.size.Magnitude > body.size.Magnitude and piece.size.Y > shape.size.Y * 0.7
		then
			body = piece
		end
	end
	local main = shape.pieces.Item_Body or body
	if main == nil or open < 0.05 then
		return {}
	end
	local long, deep = main.size.X * 0.74, main.size.Z * 0.42
	return {
		{
			at = item * CFrame.new(
				main.middle.X + long / 2 * (1 - open),
				main.middle.Y + main.size.Y * (high - 0.5),
				main.middle.Z
			),
			size = Vector3.new(long * open, 0.012, deep * math.min(1, 0.4 + 0.6 * open)),
			kind = "black",
		},
	}
end

local PAD = Vector3.new(0.24, 0.1, 0.2) -- what comes out of a bag nothing is known about

-- A bag lies on the left forearm. The right hand opens it, digs in it and takes
-- a roll out; the arm puts the bag away and the roll goes round it.
Things.kit = {
	plan = function(use: Using.Use, till: number): Common.Plan
		local out = math.clamp(0.34 * till, 0.85, 1.6)
		local roll = (if use.gives then Wrap.ROLLS[use.gives[1]] else nil) or { size = PAD, cloth = "gauze" }
		local beats: { Common.Beat } = {
			{ at = 0.02, sound = "zip", kick = Vector3.new(-0.02, -0.01, 0) },
			{ at = 0.4 * out, kick = Vector3.new(0.03, 0.01, 0) },
			{ at = 0.58 * out, sound = "rummage", kick = Vector3.new(0, -0.035, 0) },
		}
		local turns = Wrap.plan(beats, out + 0.55, till, roll.cloth, 1)
		return { beats = beats, out = out, roll = roll, turns = turns }
	end,

	pose = function(
		plan: Common.Plan,
		use: Using.Use,
		t: number,
		_: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local out = plan.out
		-- A big bag is held lower and further off, or it fills half the picture.
		local big = math.clamp(shape.size.X / 2 - 0.3, 0, 0.35)
		local away = Ease.ramp(t, out, out + 0.3)
		local over = Ease.ramp(t, out + 0.26, out + 0.58)
		local dip = Ease.land(t, 0.42 * out, 0.58 * out, 0.2) * (1 - Ease.ramp(t, 0.84 * out, out))
		local trayHand, traySide, top = Common.tray(
			low - Vector3.new(0, 0.03, 0) * dip,
			Vector3.new(-0.25, -0.35, -1.1) * big
				- Vector3.new(0, 0.25, 0.3) * math.max(0, shape.size.Y - 0.5),
			away
		)
		local open = Ease.ramp(t, 0.04, 0.4 * out)
		local slide = Ease.land(t, 0.02, 0.4 * out, 0.3) - 0.5
		local zip = Ease.window(t, -0.2, 0, 0.4 * out, 0.46 * out)
		local dig = math.sin(t * 34) * Ease.window(t, 0.56 * out, 0.6 * out, 0.78 * out, 0.84 * out)
		local item = CFrame.new(top.Position)
			* CFrame.Angles(
				math.rad(6 + 16 * open + 4 * dip),
				math.pi,
				math.rad(-5 + 4 * zip * slide + 2 * dig)
			)
		local lip = item * Vector3.new(0, shape.size.Y * math.min(use.mouth or 1, 1), 0)
		-- Opening it goes along the top, end to end; then deep in and out again.
		local zipping = lip + Vector3.new(shape.size.X * 0.5 * slide + 0.17, 0.04, 0.05)
		local inside = lip + Vector3.new(0.1 + 0.03 * dig, if shape.size.Y > 0.4 then -0.16 else -0.05, -0.08)
		local ready = Vector3.new(0.6, -0.8, -1.1) + low
		local showing = Vector3.new(0.36, -0.44, -1.1) + low
		local hand = ready
			:Lerp(zipping, zip)
			:Lerp(inside, math.min(dip, 1.1))
			:Lerp(showing, Ease.ramp(t, 0.84 * out, out + 0.1))

		local now = Wrap.pose(plan.turns, plan.limb, plan.roll.size, plan.roll.cloth, t, low)
		local onto = Ease.ramp(t, out + 0.2, plan.turns.opened)
		local at, right = Wrap.carried(now, hand, turned(38, 28, 10), onto)
		local bits = now.bits
		local given = nil
		if t > 0.72 * out and not now.gone then
			if use.gives then
				given = { which = 1, at = at }
			else
				table.insert(bits, { at = at, size = PAD, kind = "gauze" :: Using.Cloth })
			end
		end
		local tray = t < out + 0.3
		if tray then
			for _, bit in mouth(shape, item, use.mouth or 1, open) do
				table.insert(bits, bit)
			end
		end
		local lying = Common.lay(plan.limb, low, over, trayHand)
		local level = math.clamp(zip + dip, 0, 1)
		return {
			item = item - Vector3.new(0, 3, 0) * Ease.ramp(t, out + 0.24, out + 0.64),
			right = right,
			left = if tray then trayHand else lying.left,
			leg = if tray then nil else lying.leg,
			kneel = if tray then nil else lying.kneel,
			pieces = {},
			bits = bits,
			given = given,
			from = if tray then traySide else lying.from,
			fromRight = {
				shoulder = Common.CLEAR.shoulder:Lerp(right + LEVEL, level),
				pole = Common.CLEAR.pole:Lerp(ELBOW, level),
			},
			head = Vector3.new(math.rad(-1.6), 0, 0),
		}
	end,
} :: Common.Move

-- Set down in front, turned to its place and switched on.
Things.set = {
	plan = function(_: Using.Use, till: number): Common.Plan
		local count = Common.fit(1.7, till, 0.8)
		local each = (till - 1.7) / count
		local beats: { Common.Beat } = {
			{ at = 0.68, sound = "set_down", kick = Vector3.new(0, -0.07, 0) },
			{ at = 0.95, sound = "scrape", kick = Vector3.new(0.02, 0, 0) },
		}
		for i = 0, count - 1 do
			table.insert(
				beats,
				{ at = 1.7 + (i + 0.4) * each, sound = "button", kick = Vector3.new(0, -0.018, 0) }
			)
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
		local down = Ease.land(t, 0.12, 0.68, 0.12)
		local foot = Vector3.new(0, -0.55, -1.05):Lerp(Vector3.new(0.02, -0.92, -1.4), math.min(down, 1))
			+ low
		local shift = Ease.land(t, 0.88, 1.12, 0.4) * (1 - Ease.ramp(t, 1.3, 1.55))
		local item = CFrame.new(foot) * turned(12 * (1 - down) + 4, 14 * (1 - down) + 9 * shift, 0)
		local wide = shape.size.X / 2 + 0.05
		local left = item * Vector3.new(-wide, shape.size.Y * 0.35, 0.06)
		local right = item * Vector3.new(wide, shape.size.Y * 0.35, 0.06)
		-- One hand steadies it, the other presses here and there.
		local press, count = Common.round(t, 1.7, till, plan.count)
		local work = Ease.ramp(t, 1.5, 1.8) * (1 - Ease.ramp(t, till - 0.3, till))
		local spot = item
			* Vector3.new(
				if count % 2 == 0 then 0.08 else 0.02,
				shape.size.Y * (if count % 3 == 0 then 0.7 else 1),
				0.05
			)
		local tap = 0.08 * (1 - Ease.land(press, 0.22, 0.4, 0.15) * (1 - Ease.ramp(press, 0.55, 0.8)))
		right = right:Lerp(spot + Vector3.new(0.12, 0.05 + tap, 0.08), work)
		return {
			item = item,
			right = right,
			left = left,
			pieces = {},
			head = Vector3.new(math.rad(-3) * down, 0, 0),
		}
	end,
} :: Common.Move

-- Up to the eyes with both hands, two pictures.
Things.photo = {
	plan = function(_: Using.Use, till: number): Common.Plan
		local beats: { Common.Beat } = {
			{ at = 0.42, sound = "sleeve", kick = Vector3.new(0, 0.02, 0.02) },
		}
		for _, share in Things.CLICKS do
			table.insert(beats, { at = share * till, sound = "shutter", kick = Vector3.new(0.004, -0.02, 0) })
		end
		return { beats = beats }
	end,

	pose = function(
		_: Common.Plan,
		_: Using.Use,
		t: number,
		till: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local up = Ease.land(t, 0, 0.45, 0.35) * (1 - Ease.ramp(t, till - 0.25, till))
		local dip = 0
		for _, at in Things.CLICKS do
			dip += Ease.window(t, at * till - 0.08, at * till, at * till + 0.03, at * till + 0.14)
		end
		local foot = Vector3.new(0.02, -0.72, -1):Lerp(Vector3.new(0, -0.34, -0.82), up) + low
		local item = CFrame.new(foot - Vector3.new(0, 0.012 * dip, 0))
			* turned(8 * (1 - up) - 1.2 * dip, 0, 0)
		local wide = shape.size.X / 2 + 0.07
		return {
			item = item,
			right = item * Vector3.new(wide, shape.size.Y * 0.45 - 0.02 * dip, 0.05),
			left = item * Vector3.new(-wide, shape.size.Y * 0.35, 0.05),
			pieces = {},
		}
	end,
} :: Common.Move

return Things
