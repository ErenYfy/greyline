--!strict
local WeaponAnim = require("../src/shared/WeaponAnim")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

local function near(actual: number, expected: number, tolerance: number, label: string?)
	if math.abs(actual - expected) > tolerance then
		error(`{label or "value"}: expected {expected}, got {actual}`, 2)
	end
end

local function phaseNames(plan: WeaponAnim.Plan): string
	local names = {}
	for _, p in plan.phases do
		table.insert(names, p.name)
	end
	return table.concat(names, ",")
end

return {
	{
		name = "reload plans fill exactly the server's time, phases back to back",
		run = function()
			for _, kind in { "tactical", "empty", "rack" } :: { WeaponAnim.ReloadKind } do
				local plan = WeaponAnim.reloadPlan(kind, 2.9, 0.5)
				near(plan.total, 2.9, 1e-9, `{kind} total`)
				near(plan.phases[1].from, 0, 1e-9, `{kind} starts at 0`)
				near(plan.phases[#plan.phases].to, 2.9, 1e-9, `{kind} ends at total`)
				for i = 2, #plan.phases do
					near(plan.phases[i].from, plan.phases[i - 1].to, 1e-9, `{kind} gap before phase {i}`)
				end
			end
		end,
	},
	{
		name = "tactical skips the rack, empty racks for chamberTime, rack-only only racks",
		run = function()
			T.eq(phaseNames(WeaponAnim.reloadPlan("tactical", 2.4, 0.5)), "raise,magOut,fetch,insert,lower")
			local empty = WeaponAnim.reloadPlan("empty", 2.9, 0.5)
			T.eq(phaseNames(empty), "raise,magOut,fetch,insert,rack,lower")
			near(empty.phases[5].to - empty.phases[5].from, 0.5, 1e-9, "rack length")
			T.eq(phaseNames(WeaponAnim.reloadPlan("rack", 0.5, 0.5)), "raise,rack,lower")
		end,
	},
	{
		name = "rifle reload follows the 3 s study: raise ~0.3 s, insert ~1.5-2.0 s",
		run = function()
			local plan = WeaponAnim.reloadPlan("tactical", 2.5, 0.5)
			near(plan.phases[1].to, 0.3, 1e-6, "raise end")
			near(plan.phases[2].to, 0.7, 1e-6, "mag out end")
			near(plan.phases[3].to, 1.5, 1e-6, "fetch end")
			near(plan.phases[4].to, 2.0, 1e-6, "insert end")
		end,
	},
	{
		name = "the mag leaves, rides the hand back and is seated",
		run = function()
			local plan = WeaponAnim.reloadPlan("empty", 3, 0.5)
			local start = WeaponAnim.sampleReload(plan, 0.01)
			T.falsy(start.magOut, "still in at the start")
			near(start.magInsert, 1, 1e-9, "seated at start")
			local out = WeaponAnim.sampleReload(plan, (plan.phases[2].from + plan.phases[2].to) / 2)
			T.truthy(out.magOut, "out while dropping")
			T.falsy(out.magInHand, "nothing in hand yet")
			local fetch = plan.phases[3]
			local down = WeaponAnim.sampleReload(plan, fetch.from + (fetch.to - fetch.from) * 0.44)
			T.truthy(down.handAway > 0.95, "hand at the rig")
			local back = WeaponAnim.sampleReload(plan, fetch.to - 0.01)
			T.truthy(back.magInHand and back.handWell > 0.95, "back under the magwell with a mag")
			local insert = plan.phases[4]
			local seated = WeaponAnim.sampleReload(plan, insert.to - 0.01)
			T.falsy(seated.magOut, "seated by the end of insert")
			near(seated.magInsert, 1, 1e-9, "fully home")
			local rack = plan.phases[5]
			local pulled = WeaponAnim.sampleReload(plan, (rack.from + rack.to) / 2)
			T.eq(pulled.phase, "rack")
			T.truthy(pulled.handRack > 0.9, "hand on the handle")
			local after = WeaponAnim.sampleReload(plan, 3.01)
			T.eq(after.phase, nil)
			near(after.raise, 0, 1e-9, "back at the hip")
		end,
	},
	{
		name = "the jolt happens while seating, not before",
		run = function()
			local plan = WeaponAnim.reloadPlan("tactical", 2.5, 0.5)
			local maxBefore, maxDuring = 0, 0
			for i = 0, 250 do
				local t = i / 100
				local f = WeaponAnim.sampleReload(plan, t)
				if t < plan.phases[4].from then
					maxBefore = math.max(maxBefore, f.jolt)
				elseif f.phase == "insert" then
					maxDuring = math.max(maxDuring, f.jolt)
				end
			end
			near(maxBefore, 0, 1e-9, "no jolt before insert")
			T.truthy(maxDuring > 0.9, "jolt while inserting")
		end,
	},
	{
		name = "curves stay in 0..1 and end at rest",
		run = function()
			for i = 0, 100 do
				local u = i / 100
				local lift, travel, hand = WeaponAnim.boltCycle(u)
				for _, v in { lift, travel, hand, WeaponAnim.pumpCycle(u), WeaponAnim.rackTravel(u, false) } do
					T.truthy(v >= 0 and v <= 1, `curve in range at {u}`)
				end
				local down, port, push = WeaponAnim.shellCycle(u)
				T.truthy(
					down >= 0 and down <= 1 and port >= 0 and port <= 1 and push >= 0 and push <= 1,
					"shell"
				)
			end
			local lift, travel, hand = WeaponAnim.boltCycle(1)
			T.eq(lift + travel + hand, 0)
			near(WeaponAnim.rackTravel(1, false), 0, 1e-9, "handle home")
			near(WeaponAnim.rackTravel(0.3, true), 1, 1e-9, "locked slide stays back")
			near(WeaponAnim.rackTravel(1, true), 0, 1e-9, "released slide home")
		end,
	},
	{
		name = "bolt travels only while lifted",
		run = function()
			for i = 1, 99 do
				local lift, travel = WeaponAnim.boltCycle(i / 100)
				if travel > 0.01 then
					T.truthy(lift > 0.5, `bolt lifted while back at {i / 100}`)
				end
			end
		end,
	},
	{
		name = "slide kicks back and returns, or locks open when dry",
		run = function()
			near(WeaponAnim.slideKick(0.07, 0.07, false), 0, 1e-9, "home")
			near(WeaponAnim.slideKick(0.0245, 0.07, false), 1, 1e-6, "fully back a third of the way in")
			near(WeaponAnim.slideKick(0.5, 0.07, true), 1, 1e-9, "locked")
		end,
	},
	{
		name = "every weapon has an anim style",
		run = function()
			local expected = {
				p9_warden = "pistol",
				ar556_sentry = "rifle",
				m12_harrow = "shotgun",
				k45_bramble = "smg",
				sr308_longrun = "battle",
				b338_ridge = "bolt",
			}
			for id, style in expected do
				local stats = Weapons.get(id)
				T.truthy(stats ~= nil, id)
				T.eq(WeaponAnim.styleOf(stats :: any), style, id)
			end
			T.eq(WeaponAnim.styleOf({ internalMag = true, reloadTime = 0.5 }), "shotgun")
			T.eq(WeaponAnim.styleOf({ fireModes = { "bolt" }, reloadTime = 3 }), "bolt")
		end,
	},
	{
		name = "server kind wins; otherwise the chamber decides",
		run = function()
			T.eq(WeaponAnim.kindFor("rack", false), "rack")
			T.eq(WeaponAnim.kindFor(nil, true), "tactical")
			T.eq(WeaponAnim.kindFor(nil, false), "empty")
			T.eq(WeaponAnim.kindFor("shell", true), "tactical")
		end,
	},
	{
		name = "draw, holster, inspect and mag check start and end at rest",
		run = function()
			near(WeaponAnim.drawAway(0, 0.4), 1, 1e-9, "draw starts away")
			near(WeaponAnim.drawAway(0.4, 0.4), 0, 1e-9, "drawn")
			near(WeaponAnim.holsterAway(0.3, 0.3), 1, 1e-9, "holstered")
			local s = WeaponAnim.INSPECT_SECONDS
			near((WeaponAnim.inspect(0, s)), 0, 1e-9, "inspect start")
			near((WeaponAnim.inspect(s / 2, s)), 1, 1e-9, "inspect held")
			near((WeaponAnim.inspect(s, s)), 0, 1e-9, "inspect end")
			local tilt, hand, pull = WeaponAnim.magCheck(0.6, WeaponAnim.MAG_CHECK_SECONDS)
			T.truthy(tilt > 0.9 and hand > 0.9 and pull > 0.5, "mag check midway")
		end,
	},
	{
		name = "dropped pieces fall at real-world gravity",
		run = function()
			near(WeaponAnim.fall(0, 0), 0, 1e-9)
			near(WeaponAnim.fall(0.5, 0), -0.5 * WeaponAnim.GRAVITY * 0.25, 1e-9)
			T.truthy(WeaponAnim.fall(0.1, 5) > 0, "thrown up first")
		end,
	},
	{
		name = "third-person pose raises the gun while reloading and rests otherwise",
		run = function()
			local r0, l0, i0 = WeaponAnim.bodyPose(nil, 1, 2)
			T.eq(r0 + l0 + i0, 0)
			local r = WeaponAnim.bodyPose("tactical", 1.2, 2.4)
			T.truthy(r > 40, "right arm up mid reload")
			local _, left = WeaponAnim.bodyPose("tactical", 2.4 * 0.44, 2.4)
			T.truthy(left < 0, "left arm down at the rig")
		end,
	},
}
