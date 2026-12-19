--!strict
local AimModel = require("../src/shared/AimModel")
local Perception = require("../src/shared/Perception")
local T = require("./TestKit")

type Vec3 = Perception.Vec3

local tiers = AimModel.TIERS

local function near(actual: number, expected: number)
	T.truthy(math.abs(actual - expected) < 1e-8, `expected {expected}, got {actual}`)
end

local function dot(a: Vec3, b: Vec3): number
	return a.x * b.x + a.y * b.y + a.z * b.z
end

local function seeded(seed: number): () -> number
	return function()
		seed = (1664525 * seed + 1013904223) % 4294967296
		return seed / 4294967296
	end
end

local function fixed(value: number): () -> number
	return function()
		return value
	end
end

return {
	{
		name = "frozen tiers improve reaction, accuracy, recoil and bursts in order",
		run = function()
			T.truthy(table.isfrozen(tiers))
			local order = { "rookie", "regular", "veteran", "boss" }
			local expected = {
				{ 0.9, 2.6, 0.012, 0.35, 3, 0.9 },
				{ 0.6, 1.8, 0.008, 0.55, 4, 0.7 },
				{ 0.42, 1.1, 0.005, 0.75, 5, 0.55 },
				{ 0.32, 0.9, 0.004, 0.85, 6, 0.45 },
			}
			local previous = math.huge
			for i, name in order do
				local skill = tiers[name]
				T.truthy(table.isfrozen(skill), name)
				T.eq(skill.reaction, expected[i][1], name)
				T.eq(skill.baseSpread, expected[i][2], name)
				T.eq(skill.spreadPerStud, expected[i][3], name)
				T.eq(skill.recoilControl, expected[i][4], name)
				T.eq(skill.burst, expected[i][5], name)
				T.eq(skill.burstPause, expected[i][6], name)
				local spread = AimModel.spread(skill, 100, 3, false, false, 0)
				T.truthy(spread < previous, name)
				previous = spread
			end
		end,
	},
	{
		name = "spread increases with distance and each additional round",
		run = function()
			for name, skill in tiers do
				near(AimModel.spread(skill, 0, 1, false, false, 0), skill.baseSpread)
				local first = AimModel.spread(skill, 100, 1, false, false, 0)
				T.truthy(first > skill.baseSpread, name)
				near(first, skill.baseSpread + 100 * skill.spreadPerStud)
				local previous = first
				for shot = 2, skill.burst do
					local spread = AimModel.spread(skill, 100, shot, false, false, 0)
					T.truthy(spread > previous, name)
					near(spread - previous, first * 0.18 * (1 - skill.recoilControl))
					previous = spread
				end
			end
		end,
	},
	{
		name = "movement, suppression and injury stack independently of the first shot penalty",
		run = function()
			local skill = tiers.regular
			local base = AimModel.spread(skill, 50, 2, false, false, 0)
			near(AimModel.spread(skill, 50, 2, true, false, 0), base * 1.35)
			near(AimModel.spread(skill, 50, 2, false, true, 0), base * 1.6)
			near(AimModel.spread(skill, 50, 2, false, false, 1), base * 1.8)
			near(AimModel.spread(skill, 50, 2, true, true, 0.5), base * 1.35 * 1.6 * 1.4)
			T.eq(AimModel.firstShotPenalty(), 1.5)
		end,
	},
	{
		name = "seeded shots stay unit length and inside the cone including at both poles",
		run = function()
			local rng = seeded(12345)
			local aims: { Vec3 } = {
				{ x = 0, y = 1, z = 0 },
				{ x = 0, y = -1, z = 0 },
				{ x = 0.001, y = math.sqrt(1 - 1e-6), z = 0 },
				{ x = 0, y = -math.sqrt(1 - 1e-6), z = 0.001 },
				{ x = 1, y = 0, z = 0 },
				{ x = 2 / 3, y = -1 / 3, z = 2 / 3 },
			}
			local edge = math.cos(math.rad(12))
			for _, aim in aims do
				local outer = 0
				for _ = 1, 500 do
					local direction = AimModel.sampleDirection(aim, 12, rng)
					near(dot(direction, direction), 1)
					local cosine = dot(aim, direction)
					T.truthy(cosine >= edge - 1e-12)
					if cosine < math.cos(math.rad(6)) then
						outer += 1
					end
				end
				-- Three quarters of a uniform disk lies outside half its radius.
				T.truthy(outer > 330 and outer < 420, `outer samples: {outer}`)
				near(dot(aim, AimModel.sampleDirection(aim, 0, rng)), 1)
			end
		end,
	},
	{
		name = "scripted disk radii reach the center, half angle and rim",
		run = function()
			local aim = { x = 0, y = 1, z = 0 }
			near(dot(aim, AimModel.sampleDirection(aim, 20, fixed(0))), 1)
			near(dot(aim, AimModel.sampleDirection(aim, 20, fixed(0.25))), math.cos(math.rad(10)))
			near(dot(aim, AimModel.sampleDirection(aim, 20, fixed(1))), math.cos(math.rad(20)))
		end,
	},
	{
		name = "burst rolls span whole rounds and cap at two beyond 150 studs",
		run = function()
			for name, skill in tiers do
				for round = 1, skill.burst do
					local rng = fixed((round - 0.5) / skill.burst)
					T.eq(AimModel.burstLength(skill, 29, rng), round, name)
				end
				T.eq(AimModel.burstLength(skill, 150, fixed(1)), skill.burst)
				T.eq(AimModel.burstLength(skill, 150.01, fixed(0.99)), 2)
				T.eq(AimModel.burstLength(skill, 200, fixed(0)), 1)
			end
		end,
	},
	{
		name = "scripted rolls choose the head at each tier's rate and otherwise center mass",
		run = function()
			local center = { x = 1, y = 2, z = 3 }
			local head = { x = 1, y = 4, z = 3 }
			local rates: { [string]: number } = { rookie = 5, regular = 12, veteran = 30, boss = 45 }
			for name, percent in rates do
				local heads = 0
				for i = 0, 99 do
					local point = AimModel.aimPoint(center, head, tiers[name], fixed(i / 100))
					if point == head then
						heads += 1
					else
						T.eq(point, center)
					end
				end
				T.eq(heads, percent, name)
			end
		end,
	},
}
