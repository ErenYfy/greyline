--!strict
-- Hand moves with something that stays where it is: a bag in the hand, a tool
-- that is set down, a camera at the eyes.
local Common = require("./Common")
local Ease = require("../../Core/Ease")
local Using = require("../../Health/Using")

local turned = Common.turned

local Things = {}

Things.CLICKS = { 0.45, 0.8 } -- shares of the time at which a picture is taken

local WOUND = Vector3.new(0.3, -0.6, -0.85)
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

-- A bag in the left hand; the right one opens it, takes something out and
-- presses it on the body, again and again.
Things.kit = {
	plan = function(use: Using.Use, till: number): Common.Plan
		local opened = 0.58
		local count = if use.gives
			then math.min(#use.gives, Common.fit(opened, till, 1.5))
			else Common.fit(opened, till, 1.45)
		local each = (till - opened) / count
		local beats: { Common.Beat } = {
			{ at = 0.02, sound = "zip", kick = Vector3.new(-0.02, -0.01, 0) },
			{ at = 0.44, kick = Vector3.new(0.03, 0.01, 0) },
		}
		for i = 0, count - 1 do
			local start = opened + i * each
			table.insert(
				beats,
				{ at = start + 0.14 * each, sound = "rummage", kick = Vector3.new(0, -0.035, 0) }
			)
			table.insert(
				beats,
				{ at = start + 0.68 * each, sound = "cloth_press", kick = Vector3.new(0.01, -0.03, 0.03) }
			)
		end
		return { beats = beats, opened = opened, count = count }
	end,

	pose = function(
		plan: Common.Plan,
		use: Using.Use,
		t: number,
		till: number,
		shape: Common.Shape,
		low: Vector3
	): Common.Pose
		local round, count = Common.round(t, plan.opened, till, plan.count)
		if t < plan.opened then
			round = 0
		end
		local dip = Ease.land(round, 0, 0.16, 0.2) * (1 - Ease.ramp(round, 0.28, 0.4))
		-- Held up for a glance, then onto the body.
		local shown = Ease.ramp(round, 0.28, 0.42) * (1 - Ease.ramp(round, 0.52, 0.68))
		local wound = Ease.land(round, 0.52, 0.68, 0.25) * (1 - Ease.ramp(round, 0.88, 1))
		local zip = Ease.window(t, -0.2, 0, 0.44, 0.58)
		local dig = math.sin(round * 95) * Ease.window(round, 0.14, 0.17, 0.25, 0.29)
		-- A big bag is held lower and further off, or it fills half the picture.
		local big = math.clamp(shape.size.X / 2 - 0.15, 0, 0.2)
		-- The bag gives way while a hand is in it, and sinks out of the way after.
		local left = Vector3.new(-0.2, -0.85, -1.35)
			+ low
			+ Vector3.new(-0.02, -0.03, 0) * dip
			+ Vector3.new(-0.08, -0.14, 0.03) * (shown + wound)
			+ Vector3.new(-0.3, -1.1, -1.7) * big
		-- The fist has the bag by its near edge, where one sees it hold on.
		local grip = left
			+ Vector3.new(
				0.09 - shape.size.X / 2,
				math.min(0.6, shape.size.Y * 0.6),
				shape.size.Z * 0.3 + 0.12
			)
		local open = Ease.ramp(t, 0.06, 0.44) * (1 - Ease.ramp(t, till - 0.3, till - 0.05))
		local slide = Ease.land(t, 0.02, 0.44, 0.3) - 0.5
		local item = CFrame.new(left + Vector3.new(0.02, 0.06, 0))
			* CFrame.Angles(
				math.rad(-8 + 24 * open + 5 * dip),
				math.pi,
				math.rad(5 * zip * slide + 2.5 * dig)
			)
		local top = item * Vector3.new(0, shape.size.Y, 0)
		local inside = top + Vector3.new(0.14 + 0.02 * dig, if shape.size.Y > 0.3 then -0.1 else -0.02, 0.06)
		-- Opening it goes along the top, end to end.
		local zipping = top + Vector3.new(shape.size.X * 0.75 * slide + 0.1, 0.03, 0.06)
		-- Beside a big bag and nearer, not hidden behind it.
		local clear = Vector3.new(1, 0, 0.9) * big
		local rub = Ease.window(round, 0.7, 0.74, 0.84, 0.88)
		local pressing = WOUND
			+ low
			+ clear * 0.6
			+ Vector3.new(0.035 * math.sin(t * 11), 0.015 * math.cos(t * 11), 0) * rub
		local showing = Vector3.new(0.3, -0.58, -1.15) + low + clear
		local ready = Vector3.new(0.5, -0.8, -1.1) + low
		local right = ready:Lerp(zipping, zip):Lerp(inside, dip):Lerp(showing, shown):Lerp(pressing, wound)
		local given = nil
		if use.gives and round > 0.27 and round < 0.92 and t > plan.opened then
			given = {
				which = count,
				at = CFrame.new(right + Vector3.new(-0.03, 0.09 - 0.16 * dip, -0.07))
					* turned(38 - 60 * wound, 28 - 20 * wound, 10 * shown),
			}
		end
		local level = math.clamp(zip + dip + shown, 0, 1) * (1 - math.clamp(wound, 0, 1))
		return {
			item = item,
			right = right,
			left = grip,
			pieces = {},
			bits = mouth(shape, item, use.mouth or 1, open),
			given = given,
			fromRight = {
				shoulder = Common.CLEAR.shoulder:Lerp(right + LEVEL, level),
				pole = Common.CLEAR.pole:Lerp(ELBOW, level),
			},
			-- A look at the wound.
			head = Vector3.new(math.rad(-1) - math.rad(2.2) * wound, math.rad(-1.6) * wound, 0),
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
