--!native
--!optimize 2
-- Who wins a fight between two players, by what they carry: every gun and round
-- against every sort of armor, at the distances the town has.
--   lune run tools/gear measure <folder> [part] [of]    fights, a file for each part
--   lune run tools/gear show <folder>                   the tables
--
-- Both aim like people: the first shot is hurried, the sights swim, the other one
-- moves. Whoever shoots picks what is best for them: chest or head, fast or slow.
-- What isn't in it: parts on the guns, cover, and nerves.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../tests/harness")
local Items, Guns, Ball = harness.shared("Items"), harness.shared("Guns"), harness.shared("Guns/Ballistics")
local Armor, Body = harness.shared("Health/Armor"), harness.shared("Health/Body")
local Recoil = harness.shared("View/Recoil")

local STUDS = 3.57 -- per metre
local AWAY = { 30, 100, 250 } -- studs: across a yard, down the street, as far as one sees on a usual day
local TRIALS = 150
local CAREFUL = 0.4 -- seconds somebody takes who wants the first shot to hit
local LIMIT = 12 -- seconds; whoever isn't dead by then got away
local KITS = {
	{ name = "none", wears = {} },
	{ name = "cheap", wears = { "vest_soft", "helmet_steelpot" } },
	{ name = "middle", wears = { "armor_pi4", "helmet_ashby_cs" } },
	{ name = "good", wears = { "armor_pi5s", "helmet_kordava_k63", "hp_k63_visor" } },
	{ name = "best", wears = { "armor_rampart", "helmet_anvil", "hp_anvil_visor" } },
}

local random = math.random
local function gauss(): number
	return math.sqrt(-2 * math.log(1 - random())) * math.cos(2 * math.pi * random())
end

-- What is hit at this place of a standing body, from the front, the side or behind.
local function zone(x: number, y: number, turned: string): (string?, string?)
	local wide = math.abs(x)
	if y > 4 and y < 5.2 and wide < 0.6 then
		if y > 4.9 then
			return "head", "top"
		elseif turned ~= "front" then
			return "head", if turned == "side" then "ears" else "back"
		end
		return "head", if y > 4.45 then "face" else "jaw"
	elseif y >= 2 and y <= 4 then
		if turned == "side" then
			-- The arm hangs in front of half of it.
			if wide < 0.5 and random() < 0.5 then
				return "leftArm", nil
			end
			return if wide < 0.5 then (if y > 2.4 then "thorax" else "stomach") else nil, "side"
		elseif wide < 1 then
			return if y > 2.4 then "thorax" else "stomach", turned
		elseif wide < 2 then
			return if x > 0 then "leftArm" else "rightArm", nil
		end
	elseif y >= 0 and y < 2 and wide < (if turned == "side" then 0.5 else 1) then
		return if x > 0 then "leftLeg" else "rightLeg", nil
	end
	return nil, nil
end

local function worn(kit: any): { any }
	local list = {}
	for _, id in kit.wears do
		table.insert(list, { armor = Items.get(id).armor, item = {} })
	end
	return list
end

type Plan = {
	gun: any,
	ammo: any,
	away: number,
	kit: any,
	gap: number,
	head: boolean,
	wait: number,
	kicks: { any },
}

-- Seconds from seeing them to their death.
local shots, met, heads = 0, 0, 0 -- to see whether they aim like people
local function fight(plan: Plan): number
	local gun, ammo, away = plan.gun, plan.ammo, plan.away
	local body, pieces = Body.new(), worn(plan.kit)
	local metres = away / STUDS
	local share = Ball.speedAt(gun, ammo.speed, metres)
	local round = {
		damage = Ball.damage(ammo.damage, share),
		penetration = ammo.penetration * share,
		armorDamage = ammo.armorDamage,
	}
	local flight = away / (gun.muzzleSpeed * ammo.speed * (1 + share) / 2)
	local turn = random()
	local turned = if turn < 0.7 then "front" elseif turn < 0.9 then "side" else "back"
	local aimAt = if plan.head then 4.55 else 3.3
	-- A long barrel on a shoulder swims less than a pistol in two hands, and least
	-- of all with the scope that goes on a rifle for one careful shot.
	local swims = if gun.hold == "pistol" then 0.45 elseif gun.kind == "sniper" then 0.2 else 0.3
	local hurryX, hurryY = gauss() * 1.1, gauss() * 0.8
	local handX, handY, dodge, bob = gauss(), gauss(), gauss(), gauss()
	local t, burst, up, side = gun.aimTime + plan.wait, 0, 0, 0
	local left = if gun.inside then gun.inside + 1 else gun.magSize
	while t < LIMIT do
		burst += 1
		local keeps = math.exp(-plan.gap / 0.35)
		local fresh = math.sqrt(1 - keeps * keeps)
		handX, handY = keeps * handX + fresh * gauss(), keeps * handY + fresh * gauss()
		dodge, bob = keeps * dodge + fresh * gauss(), keeps * bob + fresh * gauss()
		local calm = math.exp(-(t - gun.aimTime) / 0.3)
		-- In studs at the target: the hurry, the swimming sights, and their steps.
		local offX = hurryX * calm + dodge * (0.75 + 2.4 * flight)
		local offY = hurryY * calm + bob * 0.45
		for _ = 1, ammo.pellets or 1 do
			local around, wide =
				random() * 2 * math.pi, (gun.spread + (ammo.scatter or 0)) * math.sqrt(random())
			local x = offX + math.tan(math.rad(side + handX * swims + wide * math.cos(around))) * away
			local y = aimAt + offY + math.tan(math.rad(up + handY * swims + wide * math.sin(around))) * away
			local at, area = zone(x, y, turned)
			shots += 1
			if at then
				met += 1
				heads += if at == "head" then 1 else 0
				Body.hurt(body, at, Armor.resolve(round, at, area, pieces, random).wound, random)
			end
		end
		if body.dead then
			return t + flight
		end
		local kick = plan.kicks[math.min(burst, #plan.kicks)]
		local fade = math.exp(-plan.gap / 0.18)
		up, side = (up + kick[1] * 0.8) * fade, (side + kick[2] * 0.8) * fade
		left -= 1
		t += plan.gap
		if left <= 0 then
			local time = gun.reloadTime
			t += time.empty or (time.open or 0) + (time.clip or (time.round or 0.6) * gun.magSize) + (time.close or 0)
			left, burst, up, side = gun.magSize, 0, 0, 0
		end
	end
	return LIMIT
end

local function measure(folder: string, part: number, of: number)
	math.randomseed(31 + part)
	local out = {}
	for i, gun in Guns.list do
		if i % of ~= part % of then
			continue
		end
		local kicks = {}
		for n = 1, 40 do
			local kick = Recoil.shot(gun.recoil, n, 1, "stand")
			kicks[n] = { math.deg(kick.climb), math.deg(kick.side) }
		end
		local least = 60 / gun.rpm
		local gaps = if table.find(gun.modes, "auto")
			then { least, 0.2, 0.4, 0.8 }
			else { math.max(least, 0.17), 0.4, 0.8 }
		for _, item in Items.list do
			if item.ammo == nil or item.ammo.caliber ~= gun.caliber then
				continue
			end
			for _, away in AWAY do
				for _, kit in KITS do
					local best: { number }?, mean = nil, math.huge
					for g, gap in gaps do
						if gap < least or (g > 1 and gap == gaps[1]) then
							continue
						end
						for policy = 0, 3 do
							local times, sum = {}, 0
							for n = 1, TRIALS do
								times[n] = fight({
									gun = gun,
									ammo = item.ammo,
									away = away,
									kit = kit,
									gap = gap,
									head = policy % 2 == 1,
									wait = if policy > 1 then CAREFUL else 0,
									kicks = kicks,
								})
								sum += times[n]
							end
							if sum < mean then
								best, mean = times, sum
							end
						end
					end
					table.sort(best :: any)
					table.insert(
						out,
						{ gun = gun.id, round = item.id, away = away, kit = kit.name, times = best }
					)
				end
			end
		end
	end
	print(
		string.format(
			"%d %% of all rounds hit, %d %% of those the head",
			met / shots * 100,
			heads / met * 100
		)
	)
	fs.writeFile(`{folder}/gear{part}.json`, serde.encode("json", out))
end

if process.args[1] == "measure" then
	measure(process.args[2], tonumber(process.args[3]) or 0, tonumber(process.args[4]) or 1)
end

-- How often the first of two is dead later than the second, in percent. `ahead` is
-- how many seconds earlier A saw the other one.
local function wins(a: { number }, b: { number }, ahead: number): number
	local sum = 0
	for _, x in a do
		for _, y in b do
			sum += if x - ahead < y then 1 elseif x - ahead == y then 0.5 else 0
		end
	end
	return sum / #a / #b * 100
end

local PEOPLE = {
	{ "cheap pistol", "p9_warden", "ammo_9mm_fmj", "none" },
	{ "cheap rifle", "vk74k_thistle", "ammo_545_fmj", "cheap" },
	{ "cheap, good rounds", "vk74k_thistle", "ammo_545_ap", "cheap" },
	{ "cheap bolt rifle", "ov762_verdict", "ammo_308_ap", "cheap" },
	{ "middle", "ar556_sentry", "ammo_556_fmj", "middle" },
	{ "good", "dw308_talon", "ammo_308_fmj", "good" },
	{ "best", "hn20_stratus", "ammo_308_ap", "best" },
}

local function show(folder: string)
	local times: { [string]: { number } } = {}
	for part = 0, 63 do
		if fs.isFile(`{folder}/gear{part}.json`) then
			for _, row in serde.decode("json", fs.readFile(`{folder}/gear{part}.json`)) do
				times[`{row.gun} {row.round} {row.away} {row.kit}`] = row.times
			end
		end
	end
	local function against(a: any, b: any, away: number, ahead: number): number
		return wins(times[`{a[2]} {a[3]} {away} {b[4]}`], times[`{b[2]} {b[3]} {away} {a[4]}`], ahead)
	end
	for _, ahead in { 0, 0.6 } do
		print(
			if ahead == 0
				then "Both see each other at once"
				else `The first one sees the other {ahead} s earlier`
		)
		print("wins of 100 at 30 / 100 / 250 studs, against:")
		local head = string.rep(" ", 20)
		for _, b in PEOPLE do
			head ..= string.format("%20s", b[1])
		end
		print(head)
		for _, a in PEOPLE do
			local line = string.format("%-20s", a[1])
			for _, b in PEOPLE do
				local cells = {}
				for i, away in AWAY do
					cells[i] = string.format("%d", against(a, b, away, ahead))
				end
				line ..= string.format("%20s", table.concat(cells, " / "))
			end
			print(line)
		end
		print("")
	end
	-- Every gun with the round that is best for it, against all others in the same armor.
	local best: { [string]: { number } } = {}
	for _, gun in Guns.list do
		for _, away in AWAY do
			for _, kit in KITS do
				local least = math.huge
				for _, item in Items.list do
					local row = times[`{gun.id} {item.id} {away} {kit.name}`]
					local sum = 0
					for _, time in row or {} do
						sum += time
					end
					if row and sum < least then
						best[`{gun.id} {away} {kit.name}`], least = row, sum
					end
				end
			end
		end
	end
	print("each gun with its best round against all others: gun, price, wins at 30 / 100 / 250 studs, all")
	local rows = {}
	for _, gun in Guns.list do
		local row = { gun = gun.id, all = 0, at = {} }
		for i, away in AWAY do
			local sum, count = 0, 0
			for _, other in Guns.list do
				for _, kit in if other == gun then {} else KITS do
					sum += wins(best[`{gun.id} {away} {kit.name}`], best[`{other.id} {away} {kit.name}`], 0)
					count += 1
				end
			end
			row.at[i] = sum / count
			row.all += sum / count / #AWAY
		end
		table.insert(rows, row)
	end
	table.sort(rows, function(a, b)
		return a.all > b.all
	end)
	for _, row in rows do
		print(
			string.format(
				"%-16s %7d  %3.0f %3.0f %3.0f  %3.0f",
				row.gun,
				Items.get(row.gun).price,
				row.at[1],
				row.at[2],
				row.at[3],
				row.all
			)
		)
	end
end

if process.args[1] == "show" then
	show(process.args[2])
end
