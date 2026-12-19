--!strict
local Ammo = require("../src/shared/Ammo")
local Ballistics = require("../src/shared/Ballistics")
local Items = require("../src/shared/Items")
local Melee = require("../src/shared/Melee")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

local function near(actual: number, expected: number, label: string?, tolerance: number?)
	T.truthy(
		math.abs(actual - expected) < (tolerance or 1e-6),
		`{label or "value"}: expected {expected}, got {actual}`
	)
end

local function handsNear(a: Melee.Hand, b: Melee.Hand, label: string)
	near(a.x, b.x, `{label} x`, 1e-4)
	near(a.y, b.y, `{label} y`, 1e-4)
	near(a.z, b.z, `{label} z`, 1e-4)
	near(a.roll, b.roll, `{label} roll`, 1e-4)
	near(a.tilt, b.tilt, `{label} tilt`, 1e-4)
end

local function meleeDefs(): { Types.ItemDef }
	local list = {}
	for _, def in Items.all() do
		if def.category == "Melee" then
			table.insert(list, def)
		end
	end
	return list
end

-- Rolls that always land on the low side (penetrate, no ricochet).
local function low(): number
	return 0
end

return {
	{
		name = "every melee item has usable stats and nothing else counts as melee",
		run = function()
			local count = 0
			for _, def in Items.all() do
				local stats = Melee.statsOf(def)
				if def.category == "Melee" then
					count += 1
					local s = assert(stats, `{def.id} has no melee stats`)
					T.truthy(s.damage > 0 and s.damage < 100, `{def.id} damage`)
					T.truthy(s.reach >= 1.5 and s.reach <= 5, `{def.id} reach`)
					T.truthy(s.swingTime >= 0.25 and s.swingTime <= 1.5, `{def.id} swing time`)
				else
					T.eq(stats, nil, `{def.id} is not melee`)
				end
			end
			T.truthy(count >= 5, "melee items")
			T.eq(Melee.statsOf(nil), nil)
		end,
	},
	{
		name = "swings are limited by the weapon's swing time with a little tolerance",
		run = function()
			T.truthy(Melee.ready(0, 10, 0.5), "first swing")
			T.truthy(Melee.ready(1, 1.5, 0.5), "a full swing later")
			T.truthy(Melee.ready(1, 1 + 0.5 * Melee.RATE_TOLERANCE, 0.5), "jitter")
			T.falsy(Melee.ready(1, 1 + 0.5 * Melee.RATE_TOLERANCE - 0.01, 0.5), "too soon")
			T.falsy(Melee.ready(1, 1.1, 0.8), "slow axe")
		end,
	},
	{
		name = "reach is the weapon's reach plus a small slack",
		run = function()
			for _, def in meleeDefs() do
				local s = assert(def.melee, "def.melee missing")
				local d = Melee.maxDistance(s)
				T.truthy(d > s.reach and d <= s.reach + 1, `{def.id} trace length`)
			end
		end,
	},
	{
		name = "a strike resolves like a round: full damage bare, armor coverage blocks it",
		run = function()
			local axe = assert(assert(Items.get("melee_breach2"), "melee_breach2 item").melee, "melee stats")
			local strike = Melee.strike("melee_breach2", axe)
			-- Same shape Ballistics takes for ammo.
			local asAmmo: Ammo.AmmoStats = strike
			local bare = Ballistics.resolve(asAmmo, "thorax", nil, low)
			T.truthy(bare.penetrated)
			T.eq(bare.bodyDamage, axe.damage)
			T.truthy(bare.lightBleedChance > 0, "blades bleed")
			local limb = Ballistics.resolve(asAmmo, "leftArm", nil, low)
			T.truthy(limb.fractureChance > 0, "limb hits can fracture")
			-- Class 4 plate on the thorax: even the heaviest axe is stopped
			-- (the roll needed is the 3% floor) and wears the plate a little.
			local plate: Ballistics.ArmorState =
				{ def = { class = 4, durability = 60, zones = { "thorax" } }, durability = 60 }
			local blocked = Ballistics.resolve(asAmmo, "thorax", plate, function()
				return 0.5
			end)
			T.falsy(blocked.penetrated)
			T.truthy(blocked.bodyDamage < axe.damage * 0.2, "blunt damage only")
			T.truthy(blocked.armorLoss > 0 and blocked.armorLoss < 5, "armor wear")
			-- The plate doesn't cover the arm.
			local arm = Ballistics.resolve(asAmmo, "leftArm", plate, low)
			T.truthy(arm.penetrated)
			T.eq(arm.bodyDamage, axe.damage)
		end,
	},
	{
		name = "the nearest hit in reach wins, the centre ray breaks ties",
		run = function()
			T.eq(Melee.best({}, 3), nil)
			T.eq(Melee.best({ { ray = 1, distance = 3.5 } }, 3), nil, "out of reach")
			local pick = assert(Melee.best({
				{ ray = 2, distance = 2 },
				{ ray = 1, distance = 2.5 },
				{ ray = 3, distance = 1.5 },
			}, 3))
			T.eq(pick.ray, 3)
			local tie = assert(Melee.best({ { ray = 4, distance = 2 }, { ray = 1, distance = 2 } }, 3))
			T.eq(tie.ray, 1)
			T.eq(Melee.FAN[1].yaw, 0)
			T.eq(Melee.FAN[1].pitch, 0)
			for i, r in Melee.FAN do
				T.truthy(math.abs(r.yaw) <= 15 and math.abs(r.pitch) <= 15, `fan ray {i} stays narrow`)
			end
		end,
	},
	{
		name = "a swing starts and ends at rest and is mid-strike at impact",
		run = function()
			handsNear(Melee.swingPose(0), Melee.REST, "start")
			handsNear(Melee.swingPose(1), Melee.REST, "end")
			handsNear(Melee.swingPose(-1), Melee.REST, "clamped low")
			handsNear(Melee.swingPose(2), Melee.REST, "clamped high")
			local wind = Melee.swingPose(0.3)
			local hit = Melee.swingPose(Melee.IMPACT)
			T.truthy(wind.x > Melee.REST.x and wind.y > Melee.REST.y, "wind-up goes up and right")
			T.truthy(hit.x < wind.x and hit.z < wind.z, "strike sweeps left and forward")
			T.truthy(Melee.IMPACT > 0.3 and Melee.IMPACT < 0.55, "impact inside the strike")
			-- Smooth: no jumps between small steps.
			local last = Melee.swingPose(0)
			for i = 1, 200 do
				local p = Melee.swingPose(i / 200)
				local step = math.abs(p.x - last.x) + math.abs(p.y - last.y) + math.abs(p.z - last.z)
				T.truthy(step < 0.15, `jump at {i}`)
				last = p
			end
		end,
	},
	{
		name = "drawing raises the arm from below the view to rest",
		run = function()
			handsNear(Melee.drawPose(0), Melee.HIDDEN_RIGHT, "start")
			handsNear(Melee.drawPose(Melee.DRAW_TIME), Melee.REST, "up")
			handsNear(Melee.drawPose(5), Melee.REST, "stays up")
			T.truthy(Melee.HIDDEN_LEFT.y < -1.2, "left hand out of view")
		end,
	},
}
