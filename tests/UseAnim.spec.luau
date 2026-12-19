--!strict
local Items = require("../src/shared/Items")
local Types = require("../src/shared/Types")
local UseAnim = require("../src/shared/UseAnim")
local T = require("./TestKit")

local function near(actual: number, expected: number, label: string?, tolerance: number?)
	T.truthy(
		math.abs(actual - expected) < (tolerance or 1e-6),
		`{label or "value"}: expected {expected}, got {actual}`
	)
end

local function finite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

local function handsEqual(a: UseAnim.Hand, b: UseAnim.Hand, label: string)
	near(a.x, b.x, `{label} x`, 1e-4)
	near(a.y, b.y, `{label} y`, 1e-4)
	near(a.z, b.z, `{label} z`, 1e-4)
end

local DURATIONS = { 0.4, 1.5, 2, 3, 4, 5, 9, 14, 18 }

local USABLE: { [string]: boolean } = { Medical = true, Food = true, Drink = true }

local function usableDefs(): { Types.ItemDef }
	local list = {}
	for _, def in Items.all() do
		if USABLE[def.category] then
			table.insert(list, def)
		end
	end
	return list
end

return {
	{
		name = "every usable item has an animation and a prop",
		run = function()
			local defs = usableDefs()
			T.truthy(#defs >= 20, "found the meds, food and drink")
			for _, def in defs do
				local kind = UseAnim.kindFor(def)
				local prop = UseAnim.propFor(def)
				T.truthy(kind ~= nil and UseAnim.isKind(kind), `{def.id} kind`)
				T.truthy(prop ~= nil and UseAnim.isProp(prop), `{def.id} prop`)
			end
		end,
	},
	{
		name = "items map to the expected animations",
		run = function()
			local function kindOf(id: string): string?
				local def = Items.get(id)
				return if def then UseAnim.kindFor(def) else nil
			end
			T.eq(kindOf("bandage"), "bandage")
			T.eq(kindOf("tourniquet"), "tourniquet")
			T.eq(kindOf("splint"), "splint")
			T.eq(kindOf("painkiller_numbra"), "injector")
			T.eq(kindOf("painkillers"), "pills")
			T.eq(kindOf("medkit_field"), "medkit")
			T.eq(kindOf("surgery_kit"), "surgery")
			T.eq(kindOf("ration_can"), "eat")
			T.eq(kindOf("water_bottle"), "drink")
			T.eq(kindOf("gauze_clotweave"), "bandage")
			local can = Items.get("coffee_can")
			T.eq(can and UseAnim.propFor(can), "can")
			local carton = Items.get("juice_carton")
			T.eq(carton and UseAnim.propFor(carton), "carton")
			local backpack = Items.get("daypack")
			T.eq(backpack and UseAnim.kindFor(backpack), nil)
		end,
	},
	{
		name = "kind and prop validation",
		run = function()
			T.truthy(UseAnim.isKind("drink"))
			T.falsy(UseAnim.isKind("dance"))
			T.falsy(UseAnim.isKind(3))
			T.truthy(UseAnim.isProp("medkitBox"))
			T.falsy(UseAnim.isProp(nil))
			for _, kind in UseAnim.KINDS do
				T.truthy(UseAnim.PROP_HAND[kind] ~= nil, `{kind} hand`)
			end
		end,
	},
	{
		name = "cancel rules",
		run = function()
			T.truthy(UseAnim.cancels("fire"), "firing cancels")
			T.truthy(UseAnim.cancels("sprint"), "sprinting cancels")
			T.truthy(UseAnim.cancels("cancelKey"), "cancel key")
			T.truthy(UseAnim.cancels("sameQuickKey"), "same quick key")
			T.falsy(UseAnim.cancels("walk"), "walking is allowed")
			T.falsy(UseAnim.cancels("aim"), "aiming does not cancel")
			T.falsy(UseAnim.cancels("crouch"), "crouching does not cancel")
			T.truthy(UseAnim.canCancel(1, 3))
			T.falsy(UseAnim.canCancel(3, 3), "nothing to cancel once done")
		end,
	},
	{
		name = "the effect needs the full duration and no cancel",
		run = function()
			T.truthy(UseAnim.completes(3, 3, false))
			T.truthy(UseAnim.completes(3 - UseAnim.FINISH_TOLERANCE / 2, 3, false), "timer jitter")
			T.falsy(UseAnim.completes(2.5, 3, false), "too early")
			T.falsy(UseAnim.completes(5, 3, true), "cancelled")
		end,
	},
	{
		name = "presence rises, holds and falls inside the duration",
		run = function()
			for _, d in DURATIONS do
				local raise, lower = UseAnim.phases(d)
				T.truthy(raise > 0 and lower > 0 and raise + lower < d, `{d}s phases fit`)
				near(UseAnim.presence(0, d), 0, `{d}s start`)
				near(UseAnim.presence(d, d), 0, `{d}s end`)
				near(UseAnim.presence(d / 2, d), 1, `{d}s middle`)
				near(UseAnim.presence(raise / 2, d), 0.5, `{d}s raising`)
				near(UseAnim.active(raise, d), 0, `{d}s work starts after the raise`)
				near(UseAnim.active(d - lower, d), 1, `{d}s work ends before the lower`)
				T.truthy(UseAnim.finished(d, d), `{d}s finished at the end`)
				T.falsy(UseAnim.finished(d * 0.99, d), `{d}s not finished early`)
			end
			near(UseAnim.progress(1.5, 3), 0.5)
			near(UseAnim.progress(9, 3), 1)
			near(UseAnim.progress(-1, 3), 0)
		end,
	},
	{
		name = "animations scale with the server-approved use time",
		run = function()
			-- The same fraction of a short and a long use gives the same working fraction.
			for _, frac in { 0.3, 0.5, 0.7 } do
				local short = UseAnim.active(frac * 4, 4)
				local long = UseAnim.active(frac * 8, 8)
				near(short, long, `fraction {frac}`, 0.05)
			end
			-- Whole cycles: longer uses get more wraps, never fewer than one.
			T.truthy(UseAnim.cycles("bandage", 6) > UseAnim.cycles("bandage", 3), "more wraps")
			T.eq(UseAnim.cycles("injector", 18), 1, "one stab")
			for _, kind in UseAnim.KINDS do
				for _, d in DURATIONS do
					local n = UseAnim.cycles(kind, d)
					T.truthy(n >= 1 and n == math.floor(n), `{kind} {d}s whole cycles`)
				end
			end
		end,
	},
	{
		name = "cancel drops the hands quickly and freezes the motion",
		run = function()
			local d = 5
			near(UseAnim.presence(2, d, 2), 1, "still up at the cancel")
			near(UseAnim.presence(2 + UseAnim.CANCEL_DROP / 2, d, 2), 0.5, "half way down")
			near(UseAnim.presence(2 + UseAnim.CANCEL_DROP, d, 2), 0, "down")
			T.truthy(UseAnim.finished(2 + UseAnim.CANCEL_DROP + 0.01, d, 2), "done after the drop")
			T.falsy(UseAnim.finished(2, d, 2), "not done at the cancel")
			-- Cancelled while still raising: drops from where it was, never jumps up.
			local early = UseAnim.presence(0.1, d)
			T.truthy(UseAnim.presence(0.15, d, 0.1) < early, "keeps falling")
		end,
	},
	{
		name = "gun is out of the way while the hands are up",
		run = function()
			near(UseAnim.gunLowered(0), 0)
			near(UseAnim.gunLowered(0.5), 1)
			near(UseAnim.gunLowered(1), 1)
			T.truthy(UseAnim.gunLowered(0.25) > 0 and UseAnim.gunLowered(0.25) < 1, "in between")
		end,
	},
	{
		name = "poses are finite, start and end hidden, and loop seamlessly",
		run = function()
			for _, kind in UseAnim.KINDS do
				for _, d in DURATIONS do
					handsEqual(UseAnim.pose(kind, 0, d).right, UseAnim.HIDDEN_RIGHT, `{kind} {d}s start`)
					handsEqual(UseAnim.pose(kind, d, d).left, UseAnim.HIDDEN_LEFT, `{kind} {d}s end`)
					for i = 0, 40 do
						local p = UseAnim.pose(kind, d * i / 40, d)
						for _, h in { p.right, p.left } do
							T.truthy(
								finite(h.x)
									and finite(h.y)
									and finite(h.z)
									and finite(h.roll)
									and finite(h.tilt),
								`{kind} finite`
							)
							-- Hands stay within arm's reach of the camera.
							T.truthy(math.sqrt(h.x * h.x + h.y * h.y + h.z * h.z) < 1.9, `{kind} reachable`)
						end
						local body = UseAnim.bodyPose(kind, d * i / 40, d)
						T.truthy(
							finite(body.rightShoulder.x) and finite(body.leftElbow.x),
							`{kind} body finite`
						)
					end
					-- The working motion ends where it started (the splint stays pressed on).
					if kind ~= "splint" then
						local raise, lower = UseAnim.phases(d)
						local a = UseAnim.pose(kind, raise, d).right
						local b = UseAnim.pose(kind, d - lower, d).right
						near(a.x, b.x, `{kind} {d}s loop x`, 1e-3)
						near(a.y, b.y, `{kind} {d}s loop y`, 1e-3)
					end
				end
			end
		end,
	},
	{
		name = "eating and drinking reach the mouth, the injector stabs down",
		run = function()
			local function highest(kind: UseAnim.Kind, d: number): number
				local top = -math.huge
				for i = 0, 200 do
					top = math.max(top, UseAnim.pose(kind, d * i / 200, d).right.y)
				end
				return top
			end
			T.truthy(highest("eat", 5) > -0.35, "bite at the mouth")
			T.truthy(highest("drink", 4) > -0.35, "bottle at the mouth")
			local d = 1.5
			local raise = UseAnim.phases(d)
			local work = d - raise - select(2, UseAnim.phases(d))
			local before = UseAnim.pose("injector", raise + work * 0.45, d).right.y
			local after = UseAnim.pose("injector", raise + work * 0.7, d).right.y
			T.truthy(after < before - 0.3, "stab goes down")
			-- Third person: raised to the mouth bends the elbow more than at rest.
			local lifted = UseAnim.bodyPose("drink", 2, 4).rightElbow.x
			local low = UseAnim.bodyPose("medkit", 2, 4).leftElbow.x
			T.truthy(lifted > low, "elbow bends to drink")
		end,
	},
}
