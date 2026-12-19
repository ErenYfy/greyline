--!strict
local Perception = require("../src/shared/Perception")
local T = require("./TestKit")

local senses: Perception.Senses = Perception.DEFAULT

local function near(actual: number, expected: number)
	T.truthy(math.abs(actual - expected) < 1e-8, `expected {expected}, got {actual}`)
end

return {
	{
		name = "view cone includes the half-angle and maximum distance from the eye",
		run = function()
			T.eq(senses.viewDistance, 320)
			T.eq(senses.fovDegrees, 120)
			local eye = { x = 5, y = 10, z = 20 }
			local look = { x = 0, y = 0, z = -1 }
			local function visible(x: number, y: number, z: number): boolean
				return Perception.inViewCone(eye, look, { x = x, y = y, z = z }, senses)
			end
			T.truthy(visible(5, 10, -300))
			T.falsy(visible(5, 10, -300.01))
			local edge = 50 * math.sqrt(3)
			T.truthy(visible(5 + edge, 10, -30))
			T.truthy(visible(5, 10 - edge, -30))
			T.falsy(visible(5 - edge - 0.01, 10, -30))
			T.falsy(visible(5, 10 + edge + 0.01, -30))
		end,
	},
	{
		name = "peripheral sensing includes the eye and nearby targets directly behind it",
		run = function()
			T.eq(senses.peripheralDistance, 18)
			local eye = { x = 0, y = 0, z = 0 }
			local look = { x = 1, y = 0, z = 0 }
			T.truthy(Perception.inViewCone(eye, look, eye, senses))
			T.truthy(Perception.inViewCone(eye, look, { x = -18, y = 0, z = 0 }, senses))
			T.falsy(Perception.inViewCone(eye, look, { x = -18.01, y = 0, z = 0 }, senses))
		end,
	},
	{
		name = "visibility combines distance, light, stance and movement before clamping",
		run = function()
			local visibility = Perception.visibility
			near(visibility(80, senses, 1, "stand", false), 0.875)
			near(visibility(0, senses, 0, "stand", false), 0.35)
			near(visibility(0, senses, 1, "crouch", false), 0.7)
			near(visibility(0, senses, 1, "prone", false), 0.45)
			near(visibility(80, senses, 0.5, "prone", true), 0.875 * 0.675 * 0.45 * 1.25)
			T.eq(visibility(0, senses, 1, "stand", true), 1)
			T.eq(visibility(320, senses, 1, "stand", false), 0)
			T.eq(visibility(400, senses, 1, "stand", true), 0)
			near(Perception.noticeRate(0.5), 1.1)
		end,
	},
	{
		name = "awareness rises to alert and decays without forgetting positions",
		run = function()
			local a = Perception.newAwareness()
			T.eq(a.level, 0)
			T.eq(a.lastSeen, nil)
			T.eq(a.lastHeard, nil)
			T.eq(Perception.SUSPICIOUS, 0.35)
			T.eq(Perception.ALERT, 1)
			local first = { x = 1, y = 2, z = 3 }
			local last = { x = 3, y = 2, z = 1 }
			a.lastHeard = first
			Perception.updateAwareness(a, 0.5, 0.7, first)
			near(a.level, Perception.SUSPICIOUS)
			T.eq(a.lastSeen, first)
			Perception.updateAwareness(a, 0.5, Perception.noticeRate(1), last)
			T.eq(a.level, Perception.ALERT)
			Perception.updateAwareness(a, 2, nil, nil)
			near(a.level, 0.7)
			Perception.updateAwareness(a, 1, 0, nil)
			near(a.level, 0.7)
			Perception.updateAwareness(a, 10, nil, nil)
			T.eq(a.level, 0)
			T.eq(a.lastSeen, last)
			T.eq(a.lastHeard, first)
		end,
	},
	{
		name = "sound ranges are frozen and strength falls to zero at each cutoff",
		run = function()
			T.truthy(table.isfrozen(Perception.LOUDNESS))
			T.eq(senses.hearingMultiplier, 1)
			local ranges: { [string]: number } = {
				gunshot = 420,
				suppressed = 110,
				sprint = 38,
				walk = 18,
				crouchWalk = 7,
				land = 30,
				reload = 14,
				melee = 24,
				door = 40,
				voice = 60,
				explosion = 600,
			}
			for kind, range in ranges do
				T.eq(Perception.LOUDNESS[kind], range, kind)
				near(Perception.heardStrength(kind, range / 2, 0, senses), 0.5)
				T.eq(Perception.heardStrength(kind, range, 0, senses), 0)
				T.eq(Perception.heardStrength(kind, range + 1, 0, senses), 0)
			end
		end,
	},
	{
		name = "occluders compound with hearing sensitivity and weaker sounds increase error",
		run = function()
			local listener = table.clone(senses)
			listener.hearingMultiplier = 2
			near(Perception.heardStrength("door", 22, 1, listener), 0.5)
			near(Perception.heardStrength("door", 12.1, 2, listener), 0.5)
			T.eq(Perception.heardStrength("door", 25, 2, listener), 0)
			T.eq(Perception.heardStrength("door", 0, 2, listener), 1)
			T.eq(Perception.heardPositionError(0), 27)
			T.eq(Perception.heardPositionError(0.5), 14.5)
			T.eq(Perception.heardPositionError(1), 2)
		end,
	},
	{
		name = "unknown sound kinds raise an error",
		run = function()
			local ok, err = pcall(Perception.heardStrength, "unknown", 0, 0, senses)
			T.falsy(ok)
			T.truthy(string.find(tostring(err), "unknown", 1, true) ~= nil)
		end,
	},
}
