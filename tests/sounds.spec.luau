--!strict
-- What the world sounds like: grounds, steps, hits and items in hand.
local harness = require("./harness")
local GunSounds = harness.shared("Guns/Sounds")
local Heard = harness.shared("Hideout/Heard")
local Hideout = harness.shared("Hideout")
local Items = harness.shared("Items")
local Guns = harness.shared("Guns")
local Reloads = harness.shared("View/Reloads")
local WorldSounds = harness.shared("WorldSounds")

local function person(parts: any, inside: any): any
	return { uid = "me", id = "@person", parts = parts, grids = { inside } }
end

local function at(x: number, item: any): any
	return { x = x, y = 1, turned = false, item = item }
end

return {
	["every gun set has the parts its reload plays"] = function()
		for _, gun in Guns.list do
			for name in gun.reloadTime do
				-- What a gun has no recording for stays quiet; the main ones must be there.
				local heard = 0
				for _, sound in Reloads[gun.reload][name].sounds do
					heard += if GunSounds.plays(gun.sounds, sound.name) then 1 else 0
				end
				local all = #Reloads[gun.reload][name].sounds
				assert(heard == all or false, `{gun.id} {name}: {heard} of {all}`)
			end
		end
		for name, set in GunSounds.list do
			assert(GunSounds.handling[set.handling], `{name} reloads like nothing known`)
			assert(set.volume > 0 and set.carries >= 200, name)
		end
	end,
	["a stuck handle and a fallen magazine have sounds of their own"] = function()
		-- Until they are uploaded, something the gun does have.
		for set, stand in { ar556 = "tap", boreal = "boltDown", harrow = "dry" } do
			for _, name in { "stuckPull", "stuckHit" } do
				local plays = GunSounds.plays(set, name)
				assert(plays == name or plays == stand, `{set} {name}: {plays}`)
				assert(#GunSounds.part(set, name) > 0, set)
			end
		end
		assert(GunSounds.plays("harrow", "magIn") == nil)
		assert(WorldSounds.magazine("Concrete", 0) == "guns/handling_soft/mag_drop_hard")
		assert(WorldSounds.magazine("Grass", 12) == "guns/handling_soft/mag_drop_soft_full")
	end,
	["a sound starts early enough for its click to land on the move"] = function()
		local move, rack = { at = 0.5, name = "magIn" }, { at = 0.52, name = "chamberBack" }
		local start = GunSounds.starts("ar556", move, 2)
		assert(start < 1 and start > 0.5, start)
		-- Every sound once, however the frames fall.
		local heard, last = {}, -1
		for i = 1, 130 do
			for _, due in GunSounds.due("ar556", { move, rack }, 2, last, i / 60) do
				table.insert(heard, due.name)
				assert(due.into == 0)
			end
			last = i / 60
		end
		table.sort(heard)
		assert(table.concat(heard, " ") == "chamberBack magIn", table.concat(heard, " "))
	end,
	["a click that comes too soon for its recording starts in the middle of it"] = function()
		local sound = { at = 0.05, name = "round" }
		local due = GunSounds.due("harrow", { sound }, 1, -1, 0)
		assert(#due == 1 and due[1].into > 0.05, "nothing left out")
	end,
	["every bolt, magazine and cover clicks where it stops or comes loose"] = function()
		local Cycles = harness.shared("View/Cycles")
		local OnTime = harness.shared("View/OnTime")
		for name, kinds in Reloads do
			for kind, line in kinds do
				local moments = OnTime.moments(line, name == "clip", name == "pumpTube")
				for _, sound in line.sounds do
					local best = math.huge
					for _, at in moments[sound.name] or { sound.at } do
						best = math.min(best, math.abs(at - sound.at))
					end
					-- A short pull to look at the round stops nowhere.
					assert(
						best < 1e-6 or kind == "chamber",
						`{name} {kind} {sound.name} at {sound.at}: {best}`
					)
				end
			end
		end
		for _, action in { "bolt", "pump" } do
			local cycle = Cycles.get(action)
			for _, sound in cycle.sounds do
				local stop = if sound.name == "chamberBack"
					then cycle.rack[2]
					elseif sound.name == "chamberForward" then cycle.rack[4]
					elseif sound.name == "boltUp" then cycle.lift[2]
					else cycle.lift[4]
				assert(sound.at == stop, `{action} {sound.name}`)
			end
		end
	end,
	["no two guns sound the same, with a silencer neither"] = function()
		for _, loud in { 1, 0.3 } do
			local heard: { [string]: string } = {}
			for _, gun in Guns.list do
				local sounds, volume = GunSounds.fired(gun.sounds, loud)
				local pitch = GunSounds.pitch(gun.id, sounds)
				assert(pitch > 0.75 and pitch < 1.1, `{gun.id} {pitch}`)
				if loud == 1 then
					local key = `{gun.sounds} {math.round(pitch * 100)}`
					assert(heard[key] == nil, `{gun.id} sounds like {heard[key]}`)
					heard[key] = gun.id
				elseif gun.id == "bg50_colossus" then
					local small, less = GunSounds.fired("ar556", loud)
					assert(small == sounds and less < volume)
					assert(pitch < GunSounds.pitch("ar556_sentry", small) - 0.1)
				end
			end
		end
		-- Liked as it is.
		assert(GunSounds.pitch("ar556_sentry", GunSounds.get("ar556")) == 1)
	end,
	["a bigger gun is louder and a silenced one doesn't carry"] = function()
		local function volume(name: string): number
			return GunSounds.get(name).volume
		end
		assert(volume("fifty") > volume("bolt308") and volume("bolt308") > volume("ar556"))
		assert(volume("ar556") > volume("hornet") and volume("hornet") > volume("hush"))
		assert(GunSounds.get("hush").carries < 450)
	end,
	["a silencer swaps the shot for a quiet one"] = function()
		local plain, volume, carries = GunSounds.fired("ar556", 1)
		local quiet, less, near = GunSounds.fired("ar556", 0.3)
		assert(plain == GunSounds.get("ar556") and quiet == GunSounds.get("quiet_rifle"))
		assert(less < volume and near < carries)
		assert(GunSounds.fired("hornet", 0.3) == GunSounds.get("quiet_pistol"))
		assert(GunSounds.fired("hush", 1) == GunSounds.get("hush"))
	end,
	["big rounds have a silenced shot of their own, once it is uploaded"] = function()
		for set, own in { bolt308 = "quiet_big", fifty = "quiet_huge", bramble = "quiet_45" } do
			local recording = GunSounds.get(own)
			local before = recording.shot
			recording.shot = {}
			local ordinary = GunSounds.fired(set, 0.3)
			recording.shot = { "one" }
			local now = GunSounds.fired(set, 0.3)
			recording.shot = before
			assert(now == recording, `{set} doesn't play {own}`)
			assert(ordinary ~= recording and #ordinary.shot > 0, `{set} would be silent before the upload`)
		end
		-- It is as deep as it should be already.
		assert(
			GunSounds.pitch("k45_bramble", GunSounds.get("quiet_45"))
				== GunSounds.pitch("k45_bramble", GunSounds.get("bramble"))
		)
		assert(GunSounds.pitch("k45_bramble", GunSounds.get("quiet_pistol")) < 1)
	end,
	["a shot changes with the distance and never jumps up as it gets further"] = function()
		local set = {
			shot = { "s" },
			mid = { "m" },
			far = { "f" },
			tail = "rifle",
			full = { mid = 60, far = 36 },
		} :: any
		assert(GunSounds.heard(set, 20)[1] == "s" and GunSounds.heard(set, 200)[1] == "m")
		assert(GunSounds.heard(set, 900)[1] == "f")
		-- Loudest 50 ms of the recordings, in dB.
		local level = { s = -12, m = -18, f = -11.5 }
		local before = math.huge
		for distance = 10, 1200, 10 do
			local takes, full = GunSounds.heard(set, distance)
			local loud = level[takes[1]] + 20 * math.log10(math.min(1, full / distance))
			assert(loud < before + 2.5, `{loud} after {before} at {distance}`)
			before = loud
		end
		-- What isn't recorded yet is the shot itself, and a silencer stays close by.
		set.mid, set.far = {}, {}
		assert(GunSounds.heard(set, 900)[1] == "s")
		local _, full = GunSounds.heard(set, 100)
		local _, quiet = GunSounds.heard(GunSounds.get("quiet_rifle"), 100)
		assert(quiet < full)
	end,
	["pistols, rifles, big rifles and shotguns come back differently"] = function()
		for name, tail in
			{ pistol9 = "pistol", gale = "pistol", ar556 = "rifle", bastion = "rifle", fifty = "big" }
		do
			assert(GunSounds.get(name).tail == tail, name)
		end
		assert(GunSounds.get("coach").tail == "shotgun" and GunSounds.get("hush").tail == "quiet")
	end,
	["light rain drips, heavy rain runs off the roofs, and the war is only far off"] = function()
		local function mix(rain: number): any
			return WorldSounds.ambience({ clock = 12, indoors = false, rain = rain, wind = 0 })
		end
		assert(mix(0).drizzle == 0 and mix(0.3).drizzle > 0.2 and mix(1).drizzle == 0)
		assert(mix(0.3).gutter == 0 and mix(1).gutter > 0.2)
		for roll = 0, 1, 0.05 do
			local name, outside = WorldSounds.war(roll, false)
			local _, inside = WorldSounds.war(roll, true)
			assert(name ~= "far/burst" and inside < outside)
		end
	end,
	["steps follow the ground"] = function()
		assert(WorldSounds.ground("WoodPlanks") == "wood" and WorldSounds.ground("Asphalt") == "concrete")
		assert(
			WorldSounds.impact("Glass") == "impacts/glass"
				and WorldSounds.impact("LeafyGrass") == "impacts/dirt"
		)
		assert(
			WorldSounds.case("Grass") == "impacts/case_soft"
				and WorldSounds.case("Concrete") == "impacts/case_hard"
		)
	end,
	["wet, broken and iron ground have their own steps, with the plain ones behind them"] = function()
		local function names(ground: any, wet: boolean, above: boolean): string
			return table.concat(WorldSounds.steps(ground, wet, above), " ")
		end
		assert(
			names("concrete", false, false) == "concrete" and names("concrete", true, false) == "wet concrete"
		)
		assert(names("wood", true, true) == "above wetwood wood" and names("grass", true, false) == "grass")
		assert(names("stairs", true, false) == "stairs metal")
		assert(names("rubble", false, false) == "rubble gravel concrete")
		-- A see-through block says what it stands for; anything unknown is the material.
		assert(
			WorldSounds.ground("Plastic", "stairs") == "stairs"
				and WorldSounds.ground("Wood", "lava") == "wood"
		)
		assert(WorldSounds.ground("Plastic", nil) == "concrete")
		assert(WorldSounds.case("Mud") == "impacts/case_soft")
	end,
	["nights are quieter, and each floor takes some of the rain on the roof"] = function()
		assert(WorldSounds.hush(12) == 1 and WorldSounds.hush(1) < 0.6)
		local function mix(clock: number, floors: number, hall: boolean): any
			return WorldSounds.ambience({
				clock = clock,
				indoors = true,
				rain = 1,
				wind = 0.4,
				floors = floors,
				hall = hall,
			})
		end
		assert(mix(1, 1, false).gusty < mix(12, 1, false).gusty)
		assert(mix(1, 3, false).roof < 0.3 * mix(1, 1, false).roof)
		local hall = mix(1, 1, true)
		assert(hall.tin > 0.4 and hall.roof == 0 and hall.window == 0 and mix(1, 2, false).window > 0.3)
	end,
	["a dog barks only where somebody moved, never next to anyone, and not in the rain"] = function()
		local Dogs = harness.shared("Dogs")
		local still = { at = harness.Vector3.new(0, 0, 0), moved = 2 }
		local runs = { at = harness.Vector3.new(300, 0, 0), moved = 40 }
		local walks = { at = harness.Vector3.new(0, 0, 300), moved = 30 }
		local all = { still, runs, walks }
		local count = { [runs] = 0, [walks] = 0 }
		for roll = 0, 0.999, 0.01 do
			local woken = Dogs.woken(all, 0, roll)
			assert(woken == runs or woken == walks)
			count[woken] += 1
			assert(Dogs.woken(all, 0.8, roll) == nil and Dogs.woken({ still }, 0, roll) == nil)
			local at = Dogs.place(runs, all, roll, roll)
			assert(at and (at - runs.at).Magnitude > 25 and (at - runs.at).Magnitude < 60)
		end
		assert(count[runs] > count[walks])
		local crowd = {}
		for turn = 0, 1, 0.05 do
			for _, far in { 30, 45, 55 } do
				local angle = turn * 2 * math.pi
				table.insert(crowd, {
					at = runs.at + harness.Vector3.new(math.cos(angle) * far, 0, math.sin(angle) * far),
					moved = 0,
				})
			end
		end
		assert(Dogs.place(runs, crowd, 0.3, 0.5) == nil)
		assert(Dogs.pause(0.5, true) < Dogs.pause(0.5, false))
		assert(Dogs.sound(60) == "night/dog" and Dogs.sound(300) == "night/dog_far")
	end,
	["sprinting is loud, crouching almost silent, standing makes no steps"] = function()
		local sprint, sprintReach = WorldSounds.step(18, false)
		local walk, walkReach = WorldSounds.step(11, false)
		local crouch, crouchReach = WorldSounds.step(6, true)
		assert(sprint > walk and walk > crouch and sprintReach > walkReach and walkReach > crouchReach)
		assert(WorldSounds.step(0.5, false) == nil)
		-- Steps a second, like people: creeping, walking, running.
		for speed, wanted in { [6] = 1.45, [11] = 2, [18] = 2.75 } do
			local pace = speed / WorldSounds.stride(speed)
			assert(math.abs(pace - wanted) < 0.1, `{pace} steps a second at {speed}`)
		end
		assert(WorldSounds.stride(0) > 0)
		assert(WorldSounds.gait(11) == "walk" and WorldSounds.gait(18) == "run")
	end,
	["picking up, moving and dropping an item each sound right"] = function()
		local bandage, rounds = { uid = "b", id = "bandage" }, { uid = "r", id = "ammo_556_fmj", count = 10 }
		local empty = WorldSounds.held(person({}, {}))
		local one = WorldSounds.held(person({}, { at(1, bandage) }))
		local moved = WorldSounds.held(person({}, { at(2, bandage) }))
		local both = WorldSounds.held(person({}, { at(1, bandage), at(3, rounds) }))
		assert(WorldSounds.change(empty, one) == "loot/medical")
		assert(WorldSounds.change(one, moved) == "loot/medical")
		assert(WorldSounds.change(one, both) == "loot/ammo")
		assert(WorldSounds.change(one, empty) == "loot/put")
		assert(WorldSounds.change(one, one) == nil)
		rounds.count = 25 -- more rounds onto the same stack
		local more = WorldSounds.held(person({}, { at(1, bandage), at(3, rounds) }))
		assert(WorldSounds.change(both, more) == "loot/ammo" and WorldSounds.gained(more, both) == nil)
	end,
	["a whole bag that moves sounds once, whatever is in it"] = function()
		local bag = { uid = "bag", id = "daypack", grids = { { at(1, { uid = "b", id = "bandage" }) } } }
		local worn = WorldSounds.held(person({ backpack = bag }, {}))
		local off = WorldSounds.held(person({}, { at(1, bag) }))
		assert(worn.b.place == off.b.place and WorldSounds.change(worn, off) == "loot/cloth")
	end,
	["every item has a sound for the hand"] = function()
		for _, def in Items.list do
			assert(string.match(WorldSounds.item(def.id), "^loot/%w+$"), def.id)
		end
		assert(WorldSounds.item("ar556_sentry") == "loot/gun")
	end,
	["day turns into night outside, and indoors it hums"] = function()
		local function mix(clock: number, indoors: boolean): any
			return WorldSounds.ambience({ clock = clock, indoors = indoors, rain = 0, wind = 0.3 })
		end
		local noon, midnight = mix(12, false), mix(0, false)
		assert(noon.day > 0.5 and noon.night == 0 and midnight.night > 0.2 and midnight.day == 0)
		local inside = mix(12, true)
		assert(inside.indoors > inside.day and noon.indoors == 0)
		local dusk = mix(20, false)
		assert(dusk.day > dusk.night and dusk.night > 0.1) -- the crickets start quietly
	end,
	["rain drums on the roof indoors and hushes the birds"] = function()
		local function mix(indoors: boolean, rain: number, wind: number): any
			return WorldSounds.ambience({ clock = 12, indoors = indoors, rain = rain, wind = wind })
		end
		local dry, wet, roof = mix(false, 0, 0.3), mix(false, 1, 0.8), mix(true, 1, 0.8)
		assert(dry.rain == 0 and dry.roof == 0 and dry.storm == 0)
		assert(wet.rain > 0.5 and wet.roof == 0 and wet.day < dry.day and wet.storm > 0.2)
		assert(roof.roof > 0.4 and roof.rain == 0)
		for _, sounds in { dry, wet, roof } do
			for name in WorldSounds.LOOPS do
				assert(sounds[name] >= 0 and sounds[name] <= 0.8, name)
			end
		end
	end,
	["thunder close by cracks, far away it only rolls"] = function()
		local near, loud = WorldSounds.thunder(1, false)
		local far, soft = WorldSounds.thunder(9, false)
		assert(near == "weather/thunder_near" and far == "weather/thunder_far" and loud > soft)
		local _, inside = WorldSounds.thunder(1, true)
		assert(inside < loud)
		assert(WorldSounds.door("metal", true) == "doors/metal_open")
		assert(WorldSounds.door("?", false) == "doors/wood_close")
	end,
	["deals sound like money, gun parts like tools"] = function()
		local function stash(...: any): any
			local inside = {}
			for i, item in { ... } do
				table.insert(inside, at(i, item))
			end
			return { uid = "stash", id = "@stash", grids = { inside } }
		end
		local money: any = nil
		for _, def in Items.list do
			money = if def.money then def.id else money
		end
		local part: any = nil
		for _, def in Items.list do
			part = if def.part then def.id else part
		end
		assert(money and part)
		local bandage = { uid = "b", id = "bandage" }
		local rich = WorldSounds.held(person({}, {}), stash({ uid = "m", id = money, count = 500 }))
		local bought =
			WorldSounds.held(person({}, {}), stash({ uid = "m", id = money, count = 380 }, bandage))
		assert(
			WorldSounds.deal(rich, bought) == "loot/money" and WorldSounds.deal(bought, rich) == "loot/money"
		)
		assert(WorldSounds.deal(rich, rich) == nil)

		local loose = { uid = "p", id = part }
		local bare = { uid = "g", id = "ar556_sentry", parts = {} }
		local built = { uid = "g", id = "ar556_sentry", parts = { x = loose } }
		local off = WorldSounds.held(person({}, {}), stash(bare, loose))
		local on = WorldSounds.held(person({}, {}), stash(built))
		assert(WorldSounds.deal(off, on) == "gunsmith/fit" and WorldSounds.deal(on, off) == "gunsmith/off")
		-- A whole gun that arrives is a gun, however many parts it has.
		local empty = WorldSounds.held(person({}, {}), stash())
		assert(WorldSounds.deal(empty, on) == "loot/gun")
	end,
	["a new level, a finished quest and a taken one each have a sound"] = function()
		local Quests = harness.shared("Progress/Quests")
		local before, after = Quests.new(), Quests.new()
		assert(WorldSounds.progress(before, after) == nil)
		after.quests.a = { counts = { 0 } }
		assert(WorldSounds.progress(before, after) == "menu/take")
		before.quests.a = { counts = { 0 } }
		after.quests.a = { counts = { 1 }, done = true }
		assert(WorldSounds.progress(before, after) == "menu/quest")
		after.xp = 5000
		assert(WorldSounds.progress(before, after) == "menu/level")
		assert(WorldSounds.click("start") == "menu/raid" and WorldSounds.click("nudge") == "menu/click")
	end,
	["a bullet snaps past, a slow one only rushes by, a far one isn't heard"] = function()
		local snap, close = WorldSounds.pass(850, 2)
		local _, far = WorldSounds.pass(850, 50)
		assert(snap == "passes/crack" and close > far and far > 0)
		assert(WorldSounds.pass(850, WorldSounds.PASSES + 1) == nil)
		assert(WorldSounds.pass(300, 3) == "passes/whizz" and WorldSounds.pass(300, 30) == nil)
	end,
	["boards splinter and sheets ring where a bullet comes out"] = function()
		assert(WorldSounds.impact("WoodPlanks", nil, true) == "impacts/splinter")
		assert(WorldSounds.impact("CorrodedMetal", "door_metal", true) == "impacts/sheet")
		assert(WorldSounds.impact("Brick", nil, true) == "impacts/concrete")
		assert(WorldSounds.impact("Metal", "mesh_fence") == "impacts/fence")
	end,
	["only flat hits on something hard whine away"] = function()
		assert(WorldSounds.glances("Concrete", 0.05, 0.3) and WorldSounds.glances("Metal", 0.1, 0.2))
		assert(not WorldSounds.glances("Concrete", 0.9, 0) and not WorldSounds.glances("Grass", 0.05, 0))
		assert(not WorldSounds.glances("Concrete", 0.05, 0.95), "not every time")
	end,
	["tins, pills, tools and vests feel different in the hand"] = function()
		for id, sound in
			{
				stew_can = "tin",
				water_bottle = "bottle",
				chocolate_bar = "wrapper",
				painkillers = "medical",
				multitool = "tool",
				old_watch = "small",
				burial_ledger = "paper",
				daypack = "cloth",
			}
		do
			assert(WorldSounds.item(id) == `loot/{sound}`, `{id}: {WorldSounds.item(id)}`)
		end
	end,
	["work in the hideout is heard once it is done"] = function()
		local function state(change: (any) -> ()?): any
			local new = Hideout.new()
			new.rooms.generator, new.power.left, new.made.water = 1, 5000, 2.4
			if change then
				change(new)
			end
			return new
		end
		local before = state()
		for sound, change in
			{
				["work/done"] = function(s)
					s.rooms.generator = 2
				end,
				["work/build"] = function(s)
					s.work.medical = 100
				end,
				["work/make"] = function(s)
					s.jobs.medical = { recipe = "x", ready = 100 }
				end,
				["menu/confirm"] = function(s)
					s.jobs.gym = { recipe = "x", ready = 100, took = 60 }
				end,
				["work/fuel"] = function(s)
					s.power.left = 9000
				end,
				["work/switch"] = function(s)
					s.power.on = true
				end,
				["work/collect"] = function(s)
					s.made.water = 0.4
				end,
			} :: { [string]: (any) -> () }
		do
			assert(Heard.changed(before, state(change)) == sound, sound)
		end
		local later = state(function(s)
			s.power.left, s.made.water = 4000, 3.1
		end)
		assert(Heard.changed(before, later) == nil, "time that passes makes no noise")
	end,
}
