--!strict
-- How still a gun is held, what that costs, and how guns of one kind differ.
local harness = require("./harness")
local Guns = harness.shared("Guns")
local Manners = harness.shared("Guns/Manners")
local Stamina = harness.shared("Stamina")
local Steady = harness.shared("Guns/Steady")

local DT = 1 / 60

local function run(b: any, seconds: number, wants: boolean, legs: number)
	for _ = 1, math.round(seconds / DT) do
		Steady.step(b, DT, wants, legs)
	end
end

local function seconds(weight: number, stance: string, rest: number): number
	local s = Stamina.new()
	local time = 0
	while Stamina.weary(s) == 0 and time < 200 do
		Stamina.step(s, DT, {
			sprinting = false,
			jumped = false,
			aiming = true,
			load = 0,
			legs = 1,
			slow = false,
			burden = Steady.burden(weight, stance, rest),
		})
		time += DT
	end
	return time
end

return {
	["held breath calms the sights, runs out and is paid for"] = function()
		local b = Steady.new()
		run(b, 1, true, 100)
		assert(b.holding and Steady.wander(b, "stand", 100) < 0.25, "it calms them")
		run(b, 5, true, 100)
		assert(not b.holding and b.spent, "it runs out")
		assert(Steady.wander(b, "stand", 100) > 1.5, "then they wander more than ever")
		run(b, 1, true, 100)
		assert(not b.holding, "no second go right away with the key still down")
		run(b, 8, false, 100)
		assert(math.abs(Steady.wander(b, "stand", 100) - 1) < 0.05, "and it comes back")
	end,
	["nobody holds their breath right after a long run"] = function()
		local b = Steady.new()
		run(b, 1, true, 10)
		assert(not b.holding)
		assert(Steady.wander(b, "stand", 10) > Steady.wander(b, "stand", 60) * 1.8)
	end,
	["low is steadier"] = function()
		local b = Steady.new()
		local stand, crouch, prone =
			Steady.wander(b, "stand", 100), Steady.wander(b, "crouch", 100), Steady.wander(b, "prone", 100)
		assert(prone < crouch and crouch < stand)
	end,
	["a heavy gun tires the arms, a rest takes it off them"] = function()
		local pistol, rifle = seconds(0.83, "stand", 0), seconds(2.88, "stand", 0)
		local machine = seconds(9.9, "stand", 0)
		assert(rifle > 17 and rifle < 21, `the usual rifle: {rifle} s`)
		assert(machine > 5 and machine < rifle / 2, `a machine gun: {machine} s`)
		assert(pistol > rifle * 2, `a pistol: {pistol} s`)
		assert(seconds(9.9, "prone", 0.75) > rifle * 2, "on its legs it can be held for long")
	end,
	["guns of one kind and weight still differ by how they work"] = function()
		local straight, long = Guns.get("dw556_lancer").recoil, Guns.get("tg55_alder").recoil
		-- Without what each of the two has of its own.
		local side = long.side / (Manners.tg55_alder.side or 1)
		local other = straight.side / (Manners.dw556_lancer.side or 1)
		assert(side > other * 1.05 and long.rattle > straight.rattle * 1.2)
		local grains = {}
		for _, gun in Guns.list do
			grains[gun.recoil.grain] = true
			assert(gun.recoil.kick < 0.3 and gun.recoil.tilt < 19, gun.id)
			assert(gun.aimTime > 0.1 and gun.aimTime < 0.7, gun.id)
		end
		local count = 0
		for _ in grains do
			count += 1
		end
		assert(count > #Guns.list * 0.9, "nearly every gun wanders its own way")
	end,
	["a short bullpup comes up quicker than its weight says"] = function()
		local short, long = Guns.get("dg556_falke"), Guns.get("sw20_tanager")
		assert(short.weight > long.weight and short.aimTime < long.aimTime)
	end,
}
