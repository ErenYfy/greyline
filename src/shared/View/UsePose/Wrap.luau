--!strict
-- A roll that goes round and round the limb: slowly over the front, pulled tight
-- at the top, quickly behind, and pressed down at the end. Other moves end in it.
local Common = require("./Common")
local Ease = require("../../Core/Ease")
local Using = require("../../Health/Using")

local Wrap = {}

local THICK = 0.01 -- of a layer of cloth
Wrap.SLEEVE = 0.022 -- how far the folds of a sleeve stand out from the arm
local SEEN = 0.68 -- share of a turn on the side one sees
local BACK = 200 -- degrees at which the roll goes behind the arm

-- What comes out of a bag, by the size of its roll as it lies on the shelf.
Wrap.ROLLS = {
	bandage = { size = Vector3.new(0.35, 0.18, 0.23), cloth = "olive" },
	gauze_clotweave = { size = Vector3.new(0.29, 0.1, 0.2), cloth = "gauze" },
	bandage_elastic = { size = Vector3.new(0.22, 0.37, 0.24), cloth = "elastic" },
} :: { [string]: { size: Vector3, cloth: Using.Cloth } }

export type Turns = { opened: number, pressed: number, turns: number, each: number }

-- A box of cloth around the limb. `wide` is half of it, `rise` how much further
-- it stands off in front, over what lies under it.
function Wrap.loop(
	axis: CFrame,
	wide: number,
	length: number,
	kind: Using.Cloth,
	rise: number?
): { Common.Bit }
	local bits: { Common.Bit } = {}
	local up = rise or 0
	for i = 0, 3 do
		local flat = i % 2 == 0
		local out = if i == 0 then wide + up else wide
		local turned = axis
			* CFrame.new(0, if flat then 0 else up / 2, 0)
			* CFrame.Angles(0, 0, i * math.pi / 2)
		table.insert(bits, {
			at = turned * CFrame.new(0, out + THICK / 2, 0),
			size = Vector3.new(2 * wide + 2 * THICK + (if flat then 0 else up), THICK, length),
			kind = kind,
		})
	end
	return bits
end

-- Starts at `opened`, is over at `till`. Its beats go into `beats`.
function Wrap.plan(
	beats: { Common.Beat },
	opened: number,
	till: number,
	cloth: Using.Cloth?,
	least: number
): Turns
	local pressed = till - 0.34
	local turns = math.max(least, Common.fit(opened, pressed - 0.05, 0.62))
	local each = (pressed - 0.05 - opened) / turns
	local foam = cloth == "foam"
	for i = 0, turns - 1 do
		local start = opened + i * each
		table.insert(beats, { at = start + 0.05 * each, sound = if foam then "foam_bend" else "cloth_wrap" })
		-- Pulled tight: the arm is taken along.
		table.insert(beats, { at = start + SEEN * each * 0.86, kick = Vector3.new(0.01, 0.035, 0.01) })
	end
	table.insert(beats, { at = pressed + 0.1, sound = "cloth_press", kick = Vector3.new(0, -0.04, -0.03) })
	return { opened = opened, pressed = pressed, turns = turns, each = each }
end

-- The middle of the roll, the right hand and the cloth so far. `gone` once the
-- whole roll is on the limb.
function Wrap.pose(
	plan: Turns,
	limb: Common.Limb?,
	size: Vector3,
	cloth: Using.Cloth?,
	t: number,
	low: Vector3,
	rise: number?
): { roll: CFrame, right: Vector3, bits: { Common.Bit }, gone: boolean }
	local half = Common.half(limb)
	local bits: { Common.Bit } = {}
	-- A roll turns around its longest side, which lies along the arm.
	local long = math.max(size.X, size.Y, size.Z)
	local along = if size.X == long
		then CFrame.Angles(0, math.rad(90), 0)
		elseif size.Y == long then CFrame.Angles(math.rad(90), 0, 0)
		else CFrame.new()
	-- It gets thinner with every turn.
	local done = math.clamp((t - plan.opened) / plan.each, 0, plan.turns)
	local thick = (size.X + size.Y + size.Z - long) / 4
	local _, axis = Common.limb(limb, 0.56, low)

	-- Where on its way round it is, in degrees from the lower edge of the arm.
	local part = if done >= plan.turns then 0 else done % 1
	local turn = if part < SEEN
		then 12 + (BACK - 12) * (0.1 * part / SEEN + 0.9 * Ease.ramp(part, 0.02, SEEN * 0.86))
		else BACK + (372 - BACK) * Ease.ramp(part, SEEN, 1)
	local angle = math.rad(turn)
	local count = math.floor(done)
	local out = Vector3.new(math.cos(angle), math.sin(angle), 0)
	-- A stiff splint lies nearly turn on turn, a soft bandage walks up the arm.
	local foam = cloth == "foam"
	local step = if foam then 0.03 else 0.09
	local slide = Vector3.new(0, 0, -0.09 + step * done)
	-- Around a square arm the way round is nearly square too.
	local far = (half / math.max(math.abs(out.X), math.abs(out.Y))) * 0.6 + half * 1.2 * 0.4
	far += (rise or 0) * math.max(0, out.Y)
	local wide = 1.06 + 0.04 * count
	local centre = axis * (out * (far * wide + thick) + slide)
	local roll = (axis.Rotation * CFrame.Angles(0, 0, angle * 2.5 + count * 5) * along) + centre
	local right = axis * (out * (far * wide + thick * 1.6 + 0.05) + slide) + Vector3.new(0.09, -0.05, 0.05)

	-- What's round the arm already, and the strip under the roll.
	local length = math.min(long * 0.9, 0.29)
	if cloth and t > plan.opened - 0.02 then
		for i = 1, count do
			-- Never quite straight, so each turn shows its own edge.
			local askew = math.rad(if i % 2 == 0 then -4.5 else 5.5) * (if foam then 0.25 else 1)
			local at = axis * CFrame.new(0, 0, -0.09 + step * (i - 0.5)) * CFrame.Angles(0, askew, 0)
			for _, bit in Wrap.loop(at, half + Wrap.SLEEVE - 0.004 + 0.005 * i, length, cloth, rise) do
				bit.shade = if i % 2 == 0 then 1 elseif foam then 0.94 else 0.88 -- the turns tell apart
				table.insert(bits, bit)
			end
		end
		if part > 0 then
			-- X goes down across the arm; the roll comes from there.
			local edge = half + Wrap.SLEEVE + 0.001 + 0.005 * count
			local reached = if turn < BACK - 20 then math.clamp(out.X * far * 1.4, -edge, edge) else -edge
			if edge - reached > 0.02 then
				table.insert(bits, {
					at = axis * CFrame.new((edge + reached) / 2, edge + (rise or 0) + THICK / 2, slide.Z),
					size = Vector3.new(edge - reached, THICK, length),
					kind = cloth,
				})
			end
		end
	end

	-- The flat hand presses it down at the end, and the rest of the roll is on the arm.
	local onto = Ease.ramp(t, plan.pressed - 0.1, plan.pressed)
	local down = Ease.land(t, plan.pressed, plan.pressed + 0.1, 0.4)
		- Ease.ramp(t, plan.pressed + 0.2, plan.pressed + 0.34)
	if onto > 0 then
		local front = axis * Vector3.new(0.02, half + (rise or 0) + 0.13 - 0.1 * down, 0.05)
			+ Vector3.new(0.08, -0.03, 0.04)
		right = right:Lerp(front, onto)
	end
	return { roll = roll, right = right, bits = bits, gone = onto > 0 }
end

-- A roll taken out of something: it comes along in the fist and is laid on. `t`
-- goes from `from`, when the hand has it, to `opened`. Its middle and the hand.
function Wrap.carried(
	now: { roll: CFrame, right: Vector3 },
	hand: Vector3,
	turn: CFrame,
	share: number
): (CFrame, Vector3)
	local fist = CFrame.new(Common.held(Common.CLEAR, hand, 0.05)) * turn
	return fist:Lerp(now.roll, share), hand:Lerp(now.right, share)
end

return Wrap
