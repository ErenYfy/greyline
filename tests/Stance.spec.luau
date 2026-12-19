--!strict
local Perception = require("../src/shared/Perception")
local Stance = require("../src/shared/Stance")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

local ALL: { Types.Stance } = { "stand", "crouch", "prone" }

return {
	{
		name = "tables cover every stance",
		run = function()
			T.eq(Stance.SPEED.crouch, 0.55)
			T.eq(Stance.SPEED.prone, 0.2)
			T.eq(Stance.CAMERA_OFFSET.stand, 0)
			T.truthy(Stance.CAMERA_OFFSET.prone > Stance.CAMERA_OFFSET.crouch, "prone is lowest")
			T.eq(Stance.LEAN_DEGREES, 18)
			T.truthy(Stance.LEAN_OFFSET > 0, "lean offset")
		end,
	},
	{
		name = "stance change rules",
		run = function()
			T.falsy(Stance.canChange("stand", "stand", false, false), "no-op")
			T.truthy(Stance.canChange("stand", "crouch", true, false), "crouch from sprint")
			T.falsy(Stance.canChange("stand", "prone", true, false), "no dive from sprint")
			T.truthy(Stance.canChange("stand", "prone", false, false), "drop prone")
			T.falsy(Stance.canChange("prone", "stand", false, true), "broken legs: crouch first")
			T.truthy(Stance.canChange("prone", "crouch", false, true), "broken legs can crouch")
			T.truthy(Stance.canChange("prone", "stand", false, false), "stand up")
		end,
	},
	{
		name = "transition times are symmetric and add up",
		run = function()
			T.eq(Stance.transitionTime("stand", "stand"), 0)
			for _, a in ALL do
				for _, b in ALL do
					T.eq(Stance.transitionTime(a, b), Stance.transitionTime(b, a), `{a}->{b}`)
				end
			end
			T.eq(
				Stance.transitionTime("stand", "prone"),
				Stance.transitionTime("stand", "crouch") + Stance.transitionTime("crouch", "prone")
			)
		end,
	},
	{
		name = "footstep noise and abilities",
		run = function()
			for _, s in ALL do
				for _, sprinting in { false, true } do
					local kind = Stance.noiseKind(s, sprinting)
					if kind ~= nil then
						T.truthy(Perception.LOUDNESS[kind] ~= nil, `{kind} is a loudness key`)
					end
				end
			end
			T.eq(Stance.noiseKind("stand", true), "sprint")
			T.eq(Stance.noiseKind("stand", false), "walk")
			T.eq(Stance.noiseKind("crouch", false), "crouchWalk")
			local crawl = Stance.noiseKind("prone", false)
			T.truthy(
				crawl ~= nil and Perception.LOUDNESS[crawl] < Perception.LOUDNESS.crouchWalk,
				"crawl quiet"
			)
			T.truthy(Stance.canSprint("stand") and not Stance.canSprint("crouch"), "sprint")
			T.truthy(Stance.canLean("crouch") and not Stance.canLean("prone"), "lean")
		end,
	},
}
