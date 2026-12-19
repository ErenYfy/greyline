--!strict
local Health = require("../src/shared/Health")
local NpcLogic = require("../src/shared/NpcLogic")
local T = require("./TestKit")

local function seq(values: { number }): () -> number
	local i = 0
	return function()
		i = i % #values + 1
		return values[i]
	end
end

return {
	{
		name = "raycast budget resets each frame and refuses overspending",
		run = function()
			local b = NpcLogic.newBudget(5)
			T.truthy(NpcLogic.spend(b, 1, 3))
			T.falsy(NpcLogic.spend(b, 1, 3), "over budget")
			T.eq(NpcLogic.remaining(b, 1), 2)
			T.truthy(NpcLogic.spend(b, 1, 2))
			T.falsy(NpcLogic.spend(b, 1, 1))
			T.truthy(NpcLogic.spend(b, 2, 5), "new frame")
			T.eq(NpcLogic.remaining(b, 3), 5)
		end,
	},
	{
		name = "flee on a destroyed leg or below a quarter of total HP",
		run = function()
			local s = Health.new()
			T.falsy(NpcLogic.shouldFlee(s))
			s.parts.leftLeg.hp = 0
			T.truthy(NpcLogic.shouldFlee(s), "leg destroyed")
			s = Health.new()
			local _, max = Health.total(s)
			-- Drain HP evenly to just under 25 %.
			for _, part in Health.PARTS do
				s.parts[part].hp = s.parts[part].max * 0.24
			end
			T.truthy(NpcLogic.shouldFlee(s), "low hp")
			for _, part in Health.PARTS do
				s.parts[part].hp = s.parts[part].max * 0.3
			end
			T.falsy(NpcLogic.shouldFlee(s), "30 %")
			T.truthy(max > 0)
			s.dead = true
			T.falsy(NpcLogic.shouldFlee(s), "dead NPCs don't flee")
		end,
	},
	{
		name = "injury grows with damage, broken arms and pain, clamped 0..1",
		run = function()
			local s = Health.new()
			T.eq(NpcLogic.injury(s, 0), 0)
			s.parts.rightArm.fracture = true
			local fractured = NpcLogic.injury(s, 0)
			T.truthy(fractured > 0 and fractured < 0.5)
			s.parts.rightArm.hp = 0
			s.parts.leftArm.hp = 0
			s.painUntil = 100
			local bad = NpcLogic.injury(s, 0)
			T.truthy(bad > fractured)
			T.truthy(bad <= 1)
		end,
	},
	{
		name = "tick interval slows far from players and stagger stays inside the interval",
		run = function()
			T.eq(NpcLogic.tickInterval(100), NpcLogic.NEAR_INTERVAL)
			T.eq(NpcLogic.tickInterval(601), NpcLogic.FAR_INTERVAL)
			for i = 1, 30 do
				local o = NpcLogic.stagger(i, 0.15)
				T.truthy(o >= 0 and o < 0.15)
			end
			T.truthy(NpcLogic.stagger(1, 1) ~= NpcLogic.stagger(2, 1))
		end,
	},
	{
		name = "stuck only after the minimum time with little progress",
		run = function()
			T.falsy(NpcLogic.isStuck(0, 0.5, 12))
			T.truthy(NpcLogic.isStuck(0.5, 1.5, 12))
			T.falsy(NpcLogic.isStuck(10, 1.5, 12))
			T.falsy(NpcLogic.isStuck(0, 1.5, 12, 2))
		end,
	},
	{
		name = "pickLoot takes the most valuable per cell and skips worthless items",
		run = function()
			local picked = NpcLogic.pickLoot({
				{ uid = "a", value = 1000, cells = 4 },
				{ uid = "b", value = 900, cells = 1 },
				{ uid = "c", value = 0, cells = 1 },
				{ uid = "d", value = 5000, cells = 10 },
			}, 2)
			T.eq(#picked, 2)
			T.eq(picked[1], "b")
			T.eq(picked[2], "d")
			local none = NpcLogic.pickLoot({ { uid = "z", value = 0, cells = 1 } }, 3)
			T.eq(#none, 0)
		end,
	},
	{
		name = "plan to world and door points match Greybox",
		run = function()
			local x, z = NpcLogic.planToWorld(1000, 1000, 2000)
			T.eq(x, 0)
			T.eq(z, 0)
			x, z = NpcLogic.planToWorld(0, 2000, 2000)
			T.eq(x, -1000)
			T.eq(z, 1000)
			local narrow = NpcLogic.doorPoints({ x0 = 0, y0 = 0, x1 = 40, y1 = 20 }, 4)
			T.eq(#narrow, 3, "no west door at 40 wide")
			T.eq(narrow[1].x, 20)
			T.eq(narrow[1].y, -4)
			T.eq(narrow[2].x, 44)
			T.eq(narrow[3].y, 24)
			local wide = NpcLogic.doorPoints({ x0 = 0, y0 = 0, x1 = 41, y1 = 20 }, 4)
			T.eq(#wide, 4)
			T.eq(wide[4].x, -4)
		end,
	},
	{
		name = "patrol route stays within radius, has no repeats and starts nearest",
		run = function()
			local points = {
				{ x = 10, y = 0 },
				{ x = 50, y = 0 },
				{ x = 30, y = 0 },
				{ x = 500, y = 0 },
			}
			local route = NpcLogic.patrolRoute(points, { x = 0, y = 0 }, 100, 5, seq({ 0.3, 0.7, 0.1 }))
			T.eq(#route, 3, "far point excluded")
			T.eq(route[1], 1)
			T.eq(route[2], 3)
			T.eq(route[3], 2)
			local short = NpcLogic.patrolRoute(points, { x = 0, y = 0 }, 100, 2, seq({ 0.5 }))
			T.eq(#short, 2)
			T.truthy(short[1] ~= short[2])
		end,
	},
	{
		name = "cover score prefers near spots and rejects spots next to the threat",
		run = function()
			T.truthy(NpcLogic.coverScore(5, 60, 50) < NpcLogic.coverScore(20, 60, 50))
			T.eq(NpcLogic.coverScore(5, 8, 50), math.huge)
			T.eq(NpcLogic.coverScore(60, 80, 50), math.huge)
			T.truthy(NpcLogic.coverScore(10, 15, 50) > NpcLogic.coverScore(10, 60, 50))
		end,
	},
	{
		name = "flank points sit at the radius on opposite sides",
		run = function()
			local threat = { x = 0, y = 0 }
			local from = { x = 0, y = -40 }
			local a = NpcLogic.flankPoint(threat, from, 1, 30, 90)
			local b = NpcLogic.flankPoint(threat, from, -1, 30, 90)
			T.truthy(math.abs(math.sqrt(a.x ^ 2 + a.y ^ 2) - 30) < 1e-6)
			T.truthy(math.abs(a.y) < 1e-6 and math.abs(b.y) < 1e-6)
			T.truthy(a.x * b.x < 0, "opposite sides")
			local same = NpcLogic.flankPoint(threat, threat, 1, 10)
			T.truthy(math.abs(math.sqrt(same.x ^ 2 + same.y ^ 2) - 10) < 1e-6)
		end,
	},
}
