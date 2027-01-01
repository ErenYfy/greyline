--!strict
local harness = require("./harness")
local Ailing = harness.shared("View/Ailing")
local Armor = harness.shared("Health/Armor")
local Body = harness.shared("Health/Body")
local Care = harness.shared("Health/Care")
local Fall = harness.shared("Health/Fall")
local Items = harness.shared("Items")
local Shown = harness.shared("Health/Shown")
local SpeedGuard = harness.shared("SpeedGuard")
local Treat = harness.shared("Health/Treat")
local Zones = harness.shared("Health/Zones")
local Vector3 = harness.Vector3

local FMJ = { damage = 42, penetration = 32, armorDamage = 0.4 }

local function never(): number
	return 1
end

local function always(): number
	return 0
end

local function plain(damage: number): any
	return { damage = damage, light = 0, heavy = 0, broken = 0 }
end

local function plate(class: number, extra: { [string]: any }?): any
	local armor: { [string]: any } = { class = class, durability = 60, zones = { "thorax", "stomach" } }
	for key, value in extra or {} do
		armor[key] = value
	end
	return { armor = armor, item = { uid = "a", id = "plate" } }
end

local function kit(id: string, uses: number?): any
	return { medical = Items.get(id).medical, item = { uid = id, id = id, uses = uses } }
end

local function use(body: any, choice: any, zone: string?): any
	local plan = Treat.plan(body, choice.medical, Treat.left(choice.medical, choice.item), zone)
	assert(plan, `{choice.item.id} does nothing`)
	Treat.apply(body, choice.medical, plan)
	choice.item.uses = Treat.left(choice.medical, choice.item) - plan.cost
	return plan
end

return {
	["one rifle round to the head kills, one to the chest doesn't"] = function()
		local body = Body.new()
		Body.hurt(body, "head", Armor.resolve(FMJ, "head", "face", {}, never).wound, never)
		assert(body.dead)
		body = Body.new()
		Body.hurt(body, "thorax", Armor.resolve(FMJ, "thorax", "front", {}, never).wound, never)
		assert(not body.dead and body.parts.thorax.hp == Body.MAX.thorax - 42)
	end,
	["a heavy wound that was just closed opens again when you run, but not after a while"] = function()
		local body = Body.new()
		body.parts.leftLeg.heavy = true
		Body.close(body, "leftLeg")
		assert(not body.parts.leftLeg.heavy and Body.strain(body, 1, never) == nil)
		assert(Body.strain(body, 1, always) == "leftLeg" and body.parts.leftLeg.light)
		assert(Body.strain(body, 1, always) == nil, "only once")
		body.parts.leftLeg.light = false
		Body.close(body, "leftLeg")
		for _ = 1, 400 do
			Body.tick(body, 1, false)
		end
		assert(Body.strain(body, 1, always) == nil, "healed")
	end,
	["damage a lost arm can't take reaches the rest"] = function()
		local body = Body.new()
		local before = Body.total(body)
		Body.hurt(body, "leftArm", plain(Body.MAX.leftArm + 20), never)
		assert(Body.lost(body, "leftArm") and not body.dead)
		harness.near(before - Body.total(body), Body.MAX.leftArm + 14, 1e-6)
		-- An arm alone can still kill in the end.
		for _ = 1, 40 do
			Body.hurt(body, "leftArm", plain(30), never)
		end
		assert(body.dead)
	end,
	["only limbs break"] = function()
		local body = Body.new()
		local wound = { damage = 5, light = 0, heavy = 0, broken = 1 }
		Body.hurt(body, "thorax", wound, always)
		Body.hurt(body, "leftLeg", wound, always)
		assert(not body.parts.thorax.broken and body.parts.leftLeg.broken)
	end,
	["a heavy bleed kills if nobody treats it"] = function()
		local body = Body.new()
		body.parts.thorax.heavy = true
		local seconds, cause = 0, nil
		while cause == nil and seconds < 1000 do
			cause = Body.tick(body, 0.5, { hunger = 1, thirst = 1 })
			seconds += 0.5
		end
		assert(cause == "bleeding")
		harness.near(seconds, Body.MAX.thorax / Body.HEAVY_BLEED, 1)
	end,
	["a raid makes hungry and thirsty but doesn't kill"] = function()
		local body = Body.new()
		for _ = 1, 35 * 60 do
			assert(Body.tick(body, 1, { hunger = 1, thirst = 1 }) == nil)
		end
		assert(body.water > 0 and body.water < 25 and body.energy < 45)
		for _ = 1, 3600 do
			Body.tick(body, 1, { hunger = 1, thirst = 1 })
		end
		assert(body.dead)
		-- Enemies never eat.
		body = Body.new()
		Body.tick(body, 1e5)
		assert(body.water == 100 and not body.dead)
	end,
	["wounds slow down, painkillers let you run on them"] = function()
		local body = Body.new()
		local fine = Body.effects(body)
		assert(fine.speed == 1 and fine.sprint and fine.shake == 1)
		body.parts.leftLeg.broken = true
		local hurt = Body.effects(body)
		assert(hurt.speed < 1 and not hurt.sprint and hurt.shake > 1)
		use(body, kit("painkillers"))
		local dulled = Body.effects(body)
		assert(dulled.sprint and dulled.shake == 1 and dulled.speed < 1)
	end,
	["good armor stops a round and bad armor doesn't"] = function()
		local function through(class: number): number
			local count = 0
			for i = 0, 99 do
				if
					not Armor.resolve(FMJ, "thorax", "front", { plate(class) }, function()
						return i / 100
					end).stopped
				then
					count += 1
				end
			end
			return count
		end
		assert(through(2) >= 95, `class 2: {through(2)}`)
		assert(through(3) > 40 and through(3) < 75, `class 3: {through(3)}`)
		assert(through(4) < 30, `class 4: {through(4)}`)
		assert(through(6) == 0, `class 6: {through(6)}`)
	end,
	["armor wears out and then lets rounds through"] = function()
		local piece = plate(5)
		local hits = 0
		local half = function()
			return 0.5
		end
		while Armor.resolve(FMJ, "thorax", "front", { piece }, half).stopped do
			hits += 1
			assert(hits < 100, "never wears out")
		end
		assert(hits > 3 and hits < 30, `after {hits} hits`)
		assert(piece.item.durability < piece.armor.durability)
	end,
	["a stopped round still hurts a little and never bleeds"] = function()
		local result = Armor.resolve(FMJ, "thorax", "front", { plate(6) }, never)
		local wound = result.wound
		assert(result.stopped and wound.damage > 0 and wound.damage < 42 * 0.25)
		assert(wound.light == 0 and wound.heavy == 0)
	end,
	["armor only works where it covers"] = function()
		local piece = plate(6, { covers = { "front", "back" } })
		assert(Armor.resolve(FMJ, "thorax", "front", { piece }, never).stopped)
		assert(not Armor.resolve(FMJ, "thorax", "side", { piece }, never).stopped)
		assert(not Armor.resolve(FMJ, "head", "face", { piece }, never).stopped)
	end,
	["two layers stop more than one, and getting through costs force"] = function()
		local weak = function()
			return 0.3
		end
		assert(not Armor.resolve(FMJ, "thorax", nil, { plate(3) }, weak).stopped)
		assert(Armor.resolve(FMJ, "thorax", nil, { plate(3), plate(3) }, weak).stopped)
		local result = Armor.resolve(FMJ, "thorax", nil, { plate(3) }, weak)
		assert(result.wound.damage < 42 and #result.struck == 1)
	end,
	["helmets make weak rounds glance off"] = function()
		local helmet = plate(3, { zones = { "head" }, ricochet = 0.4 })
		assert(Armor.resolve(FMJ, "head", "top", { helmet }, always).wound.damage == 0)
		local strong = { damage = 90, penetration = 80, armorDamage = 0.5 }
		assert(Armor.resolve(strong, "head", "top", { helmet }, always).wound.damage > 0)
	end,
	["hits find the right side"] = function()
		local size = Vector3.new(2, 1.6, 1)
		assert(Zones.area("thorax", Vector3.new(0.3, 0, -0.5), size) == "front")
		assert(Zones.area("thorax", Vector3.new(0.3, 0, 0.5), size) == "back")
		assert(Zones.area("thorax", Vector3.new(-1, 0, 0.2), size) == "side")
		size = Vector3.new(1.2, 1.2, 1.2)
		assert(Zones.area("head", Vector3.new(0, 0.6, 0), size) == "top")
		assert(Zones.area("head", Vector3.new(0, 0.1, -0.6), size) == "face")
		assert(Zones.area("head", Vector3.new(0, -0.4, -0.6), size) == "jaw")
		assert(Zones.area("head", Vector3.new(0.6, 0, 0), size) == "ears")
		assert(Zones.area("head", Vector3.new(0, 0, 0.6), size) == "back")
		assert(Zones.area("leftArm", Vector3.new(0, 0, 0.6), size) == nil)
	end,
	["every treatment does its job and nothing else"] = function()
		local body = Body.new()
		body.parts.leftArm.light = true
		body.parts.rightLeg.heavy = true
		body.parts.rightLeg.broken = true
		assert(use(body, kit("bandage")).zone == "leftArm" and not body.parts.leftArm.light)
		assert(Treat.plan(body, kit("bandage").medical, 1) == nil, "a bandage can't stop a heavy bleed")
		use(body, kit("tourniquet"))
		use(body, kit("splint"))
		assert(not body.parts.rightLeg.heavy and not body.parts.rightLeg.broken)
		assert(Treat.plan(body, kit("splint").medical, 1) == nil, "nothing left to do")
	end,
	["a kit heals until its points are gone"] = function()
		local body = Body.new()
		body.parts.thorax.hp = 10
		body.parts.stomach.hp = 10
		local choice = kit("medkit_pocket")
		assert(use(body, choice).zone == "thorax")
		assert(body.parts.thorax.hp == Body.MAX.thorax and choice.item.uses == 40)
		use(body, choice)
		assert(body.parts.stomach.hp == 50 and choice.item.uses == 0)
		assert(Treat.plan(body, choice.medical, choice.item.uses) == nil)
	end,
	["a lost limb needs surgery first and stays weaker"] = function()
		local body = Body.new()
		body.parts.leftLeg.hp = 0
		assert(Treat.plan(body, kit("medkit_field").medical, 300, "leftLeg") == nil)
		use(body, kit("surgery_suture"))
		local leg = body.parts.leftLeg
		assert(leg.hp == 1 and leg.max < Body.MAX.leftLeg)
		use(body, kit("medkit_field"))
		assert(leg.hp == leg.max)
	end,
	["the heal key treats the worst trouble with the simplest item"] = function()
		local body = Body.new()
		local all = {
			kit("medkit_ward"),
			kit("painkillers"),
			kit("bandage"),
			kit("tourniquet"),
			kit("splint"),
		}
		assert(Treat.pick(body, all) == nil, "healthy")
		body.pain = 5
		assert(Treat.pick(body, all).item.id == "painkillers")
		body.parts.thorax.hp -= 20
		assert(Treat.pick(body, all).item.id == "medkit_ward")
		body.parts.leftArm.broken = true
		assert(Treat.pick(body, all).item.id == "splint")
		body.parts.leftArm.light = true
		assert(Treat.pick(body, all).item.id == "bandage")
		body.parts.leftArm.heavy = true
		assert(Treat.pick(body, all).item.id == "tourniquet")
	end,
	["medical items and food are all usable"] = function()
		local medical, food = 0, 0
		for _, def in Items.list do
			local med = def.medical
			if med then
				medical += 1
				assert(med.time > 0 and med.uses >= 1 and (med.heals or #med.fixes > 0), def.id)
				local pain = table.find(med.fixes, "pain") ~= nil
				assert(pain == (med.relief ~= nil), `{def.id}: pain and relief go together`)
			end
			if def.food then
				food += 1
				assert(def.food.time > 0 and (def.food.energy > 0 or def.food.water > 0), def.id)
			end
		end
		assert(medical == 16 and food == 11)
	end,
	["falls count from the highest point, hills don't count"] = function()
		local function drop(height: number, late: boolean?): number?
			local track, y, speed = Fall.new(), 100, 0
			local floor = 100 - height
			for i = 1, 60 do
				local seen = if late and i % 7 == 0 then y else nil
				speed += 196 * Fall.EVERY
				y = math.max(floor, y - speed * Fall.EVERY)
				local fallen = Fall.step(track, seen or y, Fall.EVERY)
				if fallen then
					return fallen
				end
			end
			return nil
		end
		harness.near(drop(40) or 0, 40, 4, "clean fall")
		harness.near(drop(40, true) or 0, 40, 4, "laggy fall")
		assert(Fall.wound(6) == nil and Fall.wound(12) == nil)
		assert(Fall.wound(40).damage > 40 and Fall.wound(40).broken == 1)
		local track = Fall.new()
		for i = 1, 100 do
			assert(Fall.step(track, -i * 1.8, Fall.EVERY) == nil, "running downhill")
		end
	end,
	["a leg shot in the middle of a sprint isn't cheating"] = function()
		local guard, x = SpeedGuard.new(), 0
		for i = 1, 40 do
			local hurt = i > 10
			x += 0.25 * (if hurt then 8 else 18)
			local limit = if hurt then 8 else 18
			assert(SpeedGuard.check(guard, Vector3.new(x, 0, 0), i * 0.25, limit) == nil, `step {i}`)
		end
		-- Sprinting on after that is.
		local caught = false
		for i = 41, 60 do
			x += 0.25 * 18
			caught = caught or SpeedGuard.check(guard, Vector3.new(x, 0, 0), i * 0.25, 8) ~= nil
		end
		assert(caught)
	end,

	["the screen says which limb a bandage is for, and what is missing"] = function()
		local body = Body.new()
		assert(Care.none(body) == "You aren't hurt")
		local leg = body.parts.leftLeg
		leg.light = true
		local plan = Treat.plan(body, Items.get("bandage").medical, 1)
		assert(Care.words("bandage", plan) == "Field bandage on your left leg")
		assert(Care.words("painkillers", nil) == Items.name("painkillers"))
		assert(Care.none(body) == "You have nothing that stops the bleeding")
		leg.broken = true
		body.parts.head.heavy = true
		assert(Care.none(body) == "You have nothing that stops heavy bleeding")
		body.parts.head.heavy, leg.light = false, false
		assert(Care.none(body) == "You have no splint for a broken bone")
		assert(Care.none(body, "head") == "Nothing is wrong with your head")
	end,
	["running on a broken leg with a painkiller ruins it, but kills nobody"] = function()
		local body = Body.new()
		assert(not Body.limps(body, 1))
		body.parts.rightLeg.broken, body.relief = true, 600
		assert(Body.effects(body).sprint and Body.limps(body, 60))
		harness.near(body.parts.rightLeg.hp, 40, 1e-6)
		assert(Body.limps(body, 1000) and Body.lost(body, "rightLeg") and not body.dead)
		assert(not Body.limps(body, 1) and Body.total(body) == 450 - 70)
	end,
	["a bad arm shows which one it is, and painkillers dull it"] = function()
		local body = Body.new()
		assert(Shown.of(body).arm == 0)
		body.parts.rightArm.broken = true
		body.parts.leftArm.hp = 0
		assert(Shown.of(body).arm == -1)
		body.relief = 10
		assert(Shown.of(body).arm == -0.5 and Shown.of(body).limp == 0)
		for _, aim in { 0, 1 } do
			for clock = 0, 30, 0.1 do
				local at = Ailing.gun(-1, aim, clock)
				local _, angle = at:ToAxisAngle()
				assert(at.Position.Magnitude < 0.2 and angle < math.rad(if aim == 1 then 1.5 else 9))
			end
		end
	end,
}
