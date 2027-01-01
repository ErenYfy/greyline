--!strict
-- What shots, hits, fires and fear look like: the data and the maths behind it.
local harness = require("./harness")
local Build = harness.shared("Gunsmith")
local Cases = harness.shared("Effects/Cases")
local Flicker = harness.shared("Effects/Flicker")
local Guns = harness.shared("Guns")
local Impacts = harness.shared("Effects/Impacts")
local Muzzle = harness.shared("Effects/Muzzle")
local Pictures = harness.shared("Effects/Pictures")
local Recipes = harness.shared("Effects/Recipes")
local Soak = harness.shared("Effects/Soak")
local Strain = harness.shared("Effects/Strain")
local Surfaces = harness.shared("Map/Surfaces")
local Vector3 = harness.Vector3

local function curve(name: string, points: { { number } }, high: number)
	assert(points[1][1] == 0 and points[#points][1] == 1, `{name} doesn't run from start to end`)
	for i, point in points do
		assert(i == 1 or point[1] > points[i - 1][1], `{name} goes back in time`)
		assert(point[2] >= 0 and point[2] <= high, `{name}: {point[2]}`)
	end
end

local function with(gun: any, device: string?): any
	local copy = table.clone(gun)
	copy.device, copy.loud = device, if device == "silencer" then 0.3 else 1
	return copy
end

return {
	["every recipe can be drawn"] = function()
		for name, recipe in Recipes do
			assert(#recipe.puffs > 0, name)
			for _, puff in recipe.puffs do
				assert(Pictures.puffs[puff.picture], `{name}: no picture {puff.picture}`)
				curve(`{name} size`, puff.size, 10)
				curve(`{name} clear`, puff.clear, 1)
				assert(
					puff.clear[#puff.clear][2] > 0.5 or puff.size[#puff.size][2] < 0.05,
					`{name} pops away`
				)
				assert(puff.life[1] <= puff.life[2] and puff.speed[1] <= puff.speed[2], name)
				assert(puff.count >= 1 and puff.count <= 40, `{name}: {puff.count} at once`)
			end
		end
	end,
	["a silencer hides the flash, a hider shrinks it, a short barrel makes it big"] = function()
		local gun = Guns.get("ar556_sentry")
		local bare = Muzzle.blast(with(gun, nil), 0.5)
		local hider = Muzzle.blast(with(gun, "hider"), 0.5)
		local brake = Muzzle.blast(with(gun, "brake"), 0.5)
		local quiet = Muzzle.blast(with(gun, "silencer"), 0.5)
		assert(quiet.flash == 0 and quiet.jets == 0 and quiet.lamp == 0)
		assert(quiet.port > bare.port and quiet.smoke < bare.smoke)
		assert(hider.flash < bare.flash * 0.5 and hider.flash > 0)
		assert(brake.jets > brake.flash and #brake.ways == 2)
		local short = table.clone(gun)
		short.rig = table.clone(gun.rig)
		short.rig.points = table.clone(gun.rig.points)
		short.rig.points.Muzzle = gun.rig.points.Port:Lerp(gun.rig.points.Muzzle, 0.5)
		assert(Muzzle.blast(with(short, nil), 0.5).flash > bare.flash)
	end,
	["at night a shot lights what is near, and a burst glows instead of flickering"] = function()
		local lamp = Recipes.flash.lamp
		assert(lamp.reach > lamp.range and lamp.colour[1] > lamp.colour[3] * 1.5, "not warm")
		for _, gun in Guns.list do
			local between = 60 / gun.rpm
			if gun.rpm >= 450 then
				-- How much of the light is left when the next shot comes.
				local left = math.exp(-math.max(0, between - lamp.seconds) / lamp.fades)
				assert(left > 0.45, `{gun.id}: {left}`)
			end
		end
	end,
	["every gun has a sensible blast and a case"] = function()
		for _, gun in Guns.list do
			for _, chance in { 0, 0.5, 1 } do
				local blast = Muzzle.blast(gun, chance)
				assert(blast.flash >= 0 and blast.flash < 5, `{gun.id}: flash of {blast.flash}`)
				assert(blast.smoke > 0 and blast.port > 0 and blast.lamp <= 1.8, gun.id)
			end
			local case = Cases.of(gun.caliber)
			assert(case.long > 0.05 and case.long < 0.4 and case.wide < case.long, gun.caliber)
			assert(Cases.throw(case, 0, 0, 0).X > 5, "cases go to the right")
		end
	end,
	["a gun knows what is on its muzzle"] = function()
		local seen, uids = {}, 0
		for _, gun in Guns.list do
			local item = { uid = "gun", id = gun.id }
			Build.factory(item, function()
				uids += 1
				return `part_{uids}`
			end)
			local built = Build.gun(item)
			if built and built.device then
				seen[built.device] = true
				assert(Muzzle.kind(built) == built.device or Muzzle.kind(built) == "silencer")
			end
		end
		assert(seen.hider and seen.brake, "no factory gun has a flash hider or brake")
		assert(Muzzle.device("supp_any") == "silencer" and Muzzle.device("grip_any") == nil)
	end,
	["every surface of the map answers a bullet"] = function()
		for name, surface in Surfaces do
			local hit = Impacts.of(surface.terrain or surface.base)
			assert(Recipes[hit.recipe], `{name}: no {hit.recipe}`)
			assert(hit.mark == nil or Pictures.marks[hit.mark], `{name}: no {hit.mark}`)
		end
		assert(Impacts.of("Metal").recipe == "hit_metal" and Impacts.of("Unheard").recipe == "hit_stone")
		assert(math.abs(Impacts.scale("556", 880, 1) - 1) < 0.1)
		assert(Impacts.scale("50", 850, 1) > 1.5 and Impacts.scale("9x19", 360, 1) < 0.8)
		assert(Impacts.scale("12", 400, 8) < Impacts.scale("12", 400, 1))
	end,
	["bullets close by blur the view, and it clears again"] = function()
		local head = Vector3.new(0, 5, 0)
		local miss = Strain.miss(Vector3.new(-50, 5, 2), Vector3.new(100, 0, 0), head)
		assert(math.abs(miss - 2) < 1e-4)
		assert(math.abs(Strain.miss(Vector3.new(10, 5, 0), Vector3.new(20, 0, 0), head) - 10) < 1e-4)
		local s = Strain.new()
		assert(Strain.pass(s, Strain.CLOSE + 1, 1) == 0 and s.fear == 0)
		Strain.pass(s, 1, 1)
		local once = s.fear
		assert(once > 0.15 and once < 0.5)
		for _ = 1, 30 do
			Strain.pass(s, 1, 1.6)
		end
		assert(s.fear > once and s.fear <= 1)
		local look = Strain.step(s, 0.1, 100)
		assert(look.dark < 0.75 and look.blur < 4, "nobody could see a thing")
		for _ = 1, 300 do -- the breath takes longest
			look = Strain.step(s, 0.1, 100)
		end
		assert(look.dark < 0.01 and look.blur == 0 and look.lift < 0.01)
	end,
	["being shot at shakes the hands for a while, and it settles"] = function()
		local s = Strain.new()
		assert(Strain.beside(s, Strain.BESIDE + 0.1, 1) == 0)
		assert(Strain.beside(s, 1.5, 1) > 0 and s.shock > 0)
		Strain.hurt(s, 1)
		local once = s.shock
		assert(once > 0.4 and once < 0.7)
		for _ = 1, 5 do
			Strain.hurt(s, 1)
		end
		assert(s.shock == 1)
		local worst = 0
		for i = 1, 2000 do
			local shake = Strain.tremble(i / 60, 1)
			worst = math.max(worst, math.abs(shake.X), math.abs(shake.Y), math.abs(shake.Z))
		end
		assert(worst > 0.5 and worst <= 1.01, `{worst}`)
		assert(Strain.tremble(3, 0).Magnitude == 0)
		local seconds = 0
		while s.shock > 0 do
			Strain.step(s, 0.1, 100)
			seconds += 0.1
		end
		assert(seconds > 12 and seconds < 20, `calm after {seconds} s`)
	end,
	["tired legs make the breath heavy"] = function()
		local s, breaths = Strain.new(), 0
		for _ = 1, 600 do
			local before = s.at
			local look = Strain.step(s, 0.1, 0)
			assert(look.dark < 0.3 and math.abs(look.lift) < 0.5)
			breaths += if Strain.exhaled(before, s.at) then 1 else 0
		end
		assert(breaths > 30 and breaths < 40, `{breaths} breaths a minute`)
	end,
	["few lamps are broken, and fires never go out"] = function()
		local bad = 0
		for i = 1, 1000 do
			bad += if Flicker.bad(Flicker.seed(i * 3.7, 12, i * 1.3)) then 1 else 0
		end
		assert(bad > 60 and bad < 200, `{bad} of 1000`)
		local on, all = 0, 0
		for now = 1_800_000_000, 1_800_000_200, 0.05 do
			local lamp, fire = Flicker.lamp(now, 0.05), Flicker.fire(now, 0.4)
			assert(lamp > 0 and lamp <= 1 and fire > 0.7 and fire < 1.3)
			on, all = on + (if lamp == 1 then 1 else 0), all + 1
		end
		assert(on / all > 0.5 and on / all < 0.9, `on for {on / all}`)
	end,
	["floors get wet in the rain and dry slowly"] = function()
		assert(Soak.soaks("asphalt", 40, 1, 40) and not Soak.soaks("asphalt", 1, 20, 40))
		assert(not Soak.soaks("plaster", 40, 1, 40))
		local wet = 0
		for _ = 1, 60 do
			wet = Soak.step(wet, 0.8, 1)
		end
		assert(wet > 0.6 and wet <= 0.8)
		local dry = wet
		for _ = 1, 60 do
			dry = Soak.step(dry, 0, 1)
		end
		assert(dry < wet and dry > wet * 0.6)
	end,
}
