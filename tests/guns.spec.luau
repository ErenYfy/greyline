--!strict
local harness = require("./harness")
local GunState = harness.shared("Guns/GunState")
local Wear = harness.shared("Guns/Wear")
local Ballistics = harness.shared("Guns/Ballistics")
local Lamps = harness.shared("Guns/Lamps")
local Guns = harness.shared("Guns")
local Items = harness.shared("Items")
local Parts = harness.shared("Gunsmith/Parts")
local Projectile = harness.shared("Guns/Projectile")
local Recoil = harness.shared("View/Recoil")
local Vector3 = harness.Vector3

local gun = Guns.get("ar556_sentry")

local function auto()
	local state = GunState.new(gun, 3)
	state.mode = table.find(gun.modes, "auto")
	return state
end

return {
	["a full magazine and one in the chamber, then it locks open"] = function()
		local state, fired = auto(), 0
		for i = 1, 100 do
			if GunState.fire(gun, state, i) then
				fired += 1
			end
		end
		assert(fired == gun.magSize + 1, `{fired} shots`)
		assert(state.boltOpen and GunState.blocked(gun, state, 200) == "empty")
	end,
	["it fires at its own rate and no faster"] = function()
		local state, fired = auto(), 0
		state.mag = 1000
		for i = 0, 1999 do
			if GunState.fire(gun, state, i / 1000) then
				fired += 1
			end
		end
		harness.near(fired, 2 * gun.rpm / 60, 1)
	end,
	["shots sent early never add up to a faster gun"] = function()
		local state, fired = auto(), 0
		state.mag = 1000
		for i = 0, 4999 do
			if GunState.fire(gun, state, i / 1000, GunState.EARLY) then
				fired += 1
			end
		end
		local honest = 5 * gun.rpm / 60
		assert(fired <= honest + GunState.EARLY * gun.rpm / 60 + 1, `{fired} shots, honest is {honest}`)
	end,
	["safe means safe"] = function()
		local state = auto()
		state.mode = table.find(gun.modes, "safe")
		assert(not GunState.fire(gun, state, 1))
	end,
	["fire modes go round"] = function()
		local state, seen = auto(), {}
		for _ = 1, #gun.modes do
			seen[GunState.nextMode(gun, state)] = true
		end
		for _, mode in gun.modes do
			assert(seen[mode], mode)
		end
	end,
	["a loaded reload keeps the round in the chamber and the old magazine"] = function()
		local state = auto()
		for i = 1, 10 do
			GunState.fire(gun, state, i)
		end
		local before = GunState.rounds(state)
		local reload = GunState.startReload(gun, state, 20)
		assert(reload.kind == "loaded" and not GunState.fire(gun, state, 20.5))
		assert(not GunState.finishReload(gun, state, 21))
		assert(GunState.finishReload(gun, state, reload.endsAt))
		assert(GunState.rounds(state) == gun.magSize + 1)
		assert(#state.spares == 3 and table.find(state.spares, before - 1) ~= nil, "half-full magazine kept")
	end,
	["an empty reload chambers a round and drops the empty magazine"] = function()
		local state = auto()
		for i = 1, 40 do
			GunState.fire(gun, state, i)
		end
		local reload = GunState.startReload(gun, state, 50)
		assert(reload.kind == "empty" and GunState.finishReload(gun, state, reload.endsAt))
		assert(GunState.rounds(state) == gun.magSize and state.chambered and not state.boltOpen)
		assert(#state.spares == 2)
	end,
	["no rounds appear out of nowhere"] = function()
		local state = auto()
		local function total()
			local n = GunState.rounds(state)
			for _, rounds in state.spares do
				n += rounds
			end
			return n
		end
		local start, fired, now = total(), 0, 0
		local random = 7
		while now < 600 do
			now += 0.1
			random = (random * 1103515245 + 12345) % 2147483648
			if random % 5 == 0 then
				GunState.startReload(gun, state, now)
			elseif GunState.fire(gun, state, now) then
				fired += 1
			end
			GunState.finishReload(gun, state, now)
			assert(total() + fired == start, `{total()} + {fired} at {now}`)
		end
		assert(fired == start, "every round can be used")
		assert(not GunState.canReload(gun, state))
	end,
	["a new gun doesn't jam unless it's red hot, a worn one does"] = function()
		assert(Wear.chance(100, 0) == 0 and Wear.chance(100, 0.6) == 0 and Wear.chance(100, 1) > 0.01)
		local before = 0
		for condition = 90, 0, -10 do
			local chance = Wear.chance(condition, 0)
			assert(chance > before and chance < 0.1, `{condition}: {chance}`)
			before = chance
		end
		assert(Wear.chance(50, 0, 2) == Wear.chance(50, 0) / 2)
	end,
	["it takes about four magazines without a break to get red hot"] = function()
		local wear = Wear.new()
		for i = 1, 30 do
			Wear.fired(wear, gun, i * 0.075)
		end
		harness.near(Wear.heat(wear, 2.25), 0.27, 0.03)
		harness.near(Wear.heat(wear, 60), 0.06, 0.02)
		assert(Wear.spread(wear, 60) < 1.01)
		for i = 31, 140 do
			Wear.fired(wear, gun, i * 0.075)
		end
		assert(Wear.heat(wear, 10.5) > 0.95 and Wear.spread(wear, 10.5) > 1.5)
		assert(wear.condition < 97 and wear.condition > 90, `{wear.condition}`)
	end,
	["a jam stops the gun until it's racked, and only the stuck round is gone"] = function()
		local state = auto()
		Wear.roll(state.wear, 0)
		assert(GunState.fire(gun, state, 1) and state.wear.jammed)
		Wear.roll(state.wear, 0.999999)
		assert(GunState.blocked(gun, state, 5) == "jam" and not GunState.fire(gun, state, 5))
		local mag, spares = state.mag, #state.spares
		local reload = GunState.startReload(gun, state, 5)
		assert(reload.kind == "dud" and GunState.finishReload(gun, state, reload.endsAt) == "dud")
		assert(state.mag == mag - 1 and state.chambered and #state.spares == spares)
		assert(GunState.fire(gun, state, 9))
	end,
	["the last round can't get stuck"] = function()
		local state = auto()
		state.mag = 0
		Wear.roll(state.wear, 0)
		assert(GunState.fire(gun, state, 1) and not state.wear.jammed)
	end,
	["both sides jam on the same shot"] = function()
		local server, client = GunState.new(gun, 0), nil
		server.mode = table.find(gun.modes, "auto")
		server.mag, server.wear.condition = 10000, 40
		Wear.roll(server.wear, 0.9)
		client = GunState.copy(server)
		local now = 0
		repeat
			now += 0.08
			GunState.fire(gun, server, now)
			GunState.fire(gun, client, now + 500 + (now * 1000 % 7) / 1000, 0.12)
			assert(server.wear.jammed == client.wear.jammed, `{now}`)
		until server.wear.jammed
	end,
	["each kind of jam costs its own rounds and its own time"] = function()
		for kind, lost in { dud = 1, case = 0, feed = 2, stuck = 0 } do
			local state = auto()
			state.wear.jammed = kind
			local before = GunState.rounds(state)
			local reload = GunState.startReload(gun, state, 5)
			assert(reload.kind == kind and not GunState.hurry(gun, state, 5))
			assert(GunState.finishReload(gun, state, reload.endsAt) == kind)
			assert(GunState.rounds(state) == before - lost and state.wear.jammed == nil, kind)
			assert(state.chambered and not state.boltOpen)
		end
		local times = gun.reloadTime
		assert(times.dud < times.case and times.case < times.stuck and times.stuck < times.feed)
		-- Two rounds and no more: the gun is empty, and says so.
		local state = auto()
		state.mag, state.wear.jammed = 1, "feed"
		GunState.finishReload(gun, state, GunState.startReload(gun, state, 5).endsAt)
		assert(GunState.rounds(state) == 0 and state.boltOpen and GunState.blocked(gun, state, 20) == "empty")
	end,
	["what jams a gun follows from its cause"] = function()
		local function share(any: any, kind: string, condition: number, heat: number, heft: number?): number
			local total, found = 0, 0
			for _, one in Wear.kinds(any, condition, heat, heft or 1) do
				total += one.share
				found += if one.kind == kind then one.share else 0
			end
			return found / total
		end
		assert(share(gun, "stuck", 80, 0) == 0, "a cold gun in fair shape never sticks")
		assert(share(gun, "stuck", 80, 1) > 0.4 and share(gun, "stuck", 5, 0) > 0.2)
		assert(share(gun, "case", 20, 0) > share(gun, "case", 90, 0))
		assert(share(gun, "feed", 60, 0, 1.3) > 2 * share(gun, "feed", 60, 0, 1), "a drum feeds badly")
		-- The draw is the share: a thousand of them come out as they should.
		local counted, wear = 0, Wear.new(60)
		for i = 0, 999 do
			wear.draw = i / 1000
			counted += if Wear.kind(wear, gun, 1) == "case" then 1 else 0
		end
		harness.near(counted / 1000, share(gun, "case", 60, 0), 0.01)
	end,
	["guns only jam in ways they can, and some never do"] = function()
		for _, any in Guns.list do
			local ways = {}
			for _, one in Wear.kinds(any, 0, 1, 1) do
				table.insert(ways, one.kind)
				assert(any.reloadTime[one.kind], any.id)
			end
			local expected = if any.reload == "cylinder" or any.reload == "breakOpen"
				then ""
				elseif any.action ~= "self" then "dud stuck"
				elseif any.inside then "dud case stuck"
				else "dud case feed stuck"
			assert(table.concat(ways, " ") == expected, `{any.id}: {table.concat(ways, " ")}`)
			if expected == "" then
				local state = GunState.new(any, 0)
				state.wear.condition = 0
				Wear.roll(state.wear, 0)
				assert(GunState.fire(any, state, 1) and state.wear.jammed == nil, any.id)
			end
		end
	end,
	["pressed twice the old magazine is gone and the new one in a quarter sooner"] = function()
		for _, any in Guns.list do
			local function begun(): any
				local state = GunState.new(any, 2)
				state.mag, state.loose = math.max(0, (any.inside or any.magSize) - 3), 5
				assert(GunState.startReload(any, state, 10), any.id)
				return state
			end
			local slow, state = begun(), begun()
			if any.inside or any.reload == "beltBox" then
				assert(not GunState.hurry(any, state, 10.1), `{any.id} can't be hurried`)
				continue
			end
			assert(GunState.hurry(any, state, 10 + GunState.HURRY))
			local share = (state.reload.endsAt - 10) / (slow.reload.endsAt - 10)
			harness.near(share, 0.75, 0.01, any.id)
			assert(not GunState.hurry(any, state, 10.1), "not twice")
			assert(GunState.finishReload(any, state, state.reload.endsAt) == "fast")
			assert(#state.spares == 1 and #state.hefts == 1 and state.mag == any.magSize, any.id)
			assert(not GunState.hurry(any, slow, 10 + GunState.HURRY + 0.01), "too late")
		end
	end,
	["an empty gun has nothing to hurry"] = function()
		local state = auto()
		state.mag, state.chambered = 0, false
		assert(GunState.startReload(gun, state, 1).kind == "empty" and not GunState.hurry(gun, state, 1.1))
	end,
	["the magazine that goes in decides how long it takes"] = function()
		local state = auto()
		state.mag, state.spares, state.hefts = 3, { 10, 60 }, { 0.8, 1.2 }
		local reload = GunState.startReload(gun, state, 0)
		harness.near(reload.endsAt, gun.reloadTime.loaded * 1.2, 1e-6)
		GunState.finishReload(gun, state, reload.endsAt)
		assert(state.heft == 1.2 and state.hefts[1] == 0.8 and state.hefts[2] == 1)
		reload = GunState.startReload(gun, state, 10) -- 60 in it: nothing better
		assert(reload == nil)
		-- Working the action takes as long with a heavy one.
		state = auto()
		state.mag, state.chambered, state.spares, state.hefts = 0, false, { 60 }, { 1.2 }
		reload = GunState.startReload(gun, state, 0)
		harness.near(reload.endsAt, gun.reloadTime.empty + gun.reloadTime.loaded * 0.2, 1e-6)
	end,
	["reload times follow from the gun and stay near what they were"] = function()
		local Drills = harness.shared("Guns/Drills")
		local GunLoad = harness.shared("Inventory/GunLoad")
		local loaded, count = 0, 0
		for _, any in Guns.list do
			local last, sizes = 0, {}
			for _, def in Items.list do
				if def.magazine and table.find(def.magazine.fits, any.id) and not any.inside then
					table.insert(sizes, def)
				end
			end
			table.sort(sizes, function(a: any, b: any)
				return a.magazine.size < b.magazine.size
			end)
			for i, def in sizes do
				local heft = GunLoad.heft(any, { id = def.id, uid = "" })
				assert(heft >= 0.8 and heft <= 1.4, `{def.id}: {heft}`)
				-- More rounds never go in sooner, but for a few grams of tin or plastic.
				local before = sizes[i - 1]
				local bigger = before and before.magazine.size < def.magazine.size
				assert(not bigger or heft > last - 0.03, `{def.id} in {any.id}: {heft} after {last}`)
				last = heft
				if
					def.magazine.size == any.magSize and (i == 1 or sizes[i - 1].magazine.size ~= any.magSize)
				then
					loaded += any.reloadTime.loaded * heft
					count += 1
				end
			end
		end
		harness.near(loaded / count, 2.26, 0.1, "the usual reload")
		local bullpup, plain = Guns.get("cm85_rampart"), Guns.get("ar556_sentry")
		assert(bullpup.reloadTime.loaded > plain.reloadTime.loaded * 1.1, "behind the grip")
		assert(Guns.get("bh9_cicada").reloadTime.loaded < plain.reloadTime.loaded, "in the grip")
		assert(Guns.get("tg55_alder").reloadTime.loaded > plain.reloadTime.loaded, "hooked in")
		assert(Drills.tg55_alder.reload == "rockCatch")
	end,
	["a gun has the lights and lasers its parts have"] = function()
		local Gunsmith = harness.shared("Gunsmith")
		local part = Gunsmith.part("tac_combo")
		local n = 0
		local rifle = { uid = "gun", id = gun.id }
		Gunsmith.factory(rifle, function()
			n += 1
			return `p{n}`
		end)
		assert(#Lamps.modes(Lamps.of(rifle, gun)) == 1)
		local put = false
		for _, spot in Gunsmith.spots(rifle) do
			if not put and table.find(spot.slot.kinds, "tactical") then
				spot.holder.parts = spot.holder.parts or {}
				spot.holder.parts[spot.slot.name] = { uid = "lamp", id = "tac_combo" }
				put = true
			end
		end
		assert(put, "nowhere to put a light")
		local before = part.points
		part.points = { Light = harness.Vector3.new(0, 0, -0.1), Laser = harness.Vector3.new(0, 0.02, -0.1) }
		local lamps = Lamps.of(rifle, gun)
		part.points = before
		assert(#lamps == 2 and table.concat(Lamps.modes(lamps), " ") == "off light laser both")
		local mode, seen = "off", {}
		for i = 1, 4 do
			mode = Lamps.next(lamps, mode)
			seen[i] = mode
		end
		assert(table.concat(seen, " ") == "light laser both off")
		for _, lamp in lamps do
			assert(lamp.frame.LookVector.Z < -0.999 and lamp.frame.Position.Z < 0)
		end
		assert(
			Lamps.next({}, "off") == "off" and Lamps.on("laser", "both") and not Lamps.on("light", "laser")
		)
		assert(not Lamps.on("infrared", "both") and Lamps.on("infrared", "infrared"))
		assert(Lamps.glint(0, 20) > 0.9 and Lamps.glint(5, 20) == 0 and Lamps.glint(0, 600) == 0)
		assert(Lamps.glare(0, 20) > 0.9 and Lamps.glare(40, 20) == 0 and Lamps.glare(0, 400) == 0)
	end,
	["infrared is only on the switch for eyes behind a tube, and every light has its look"] = function()
		local lamps = { { kind = "light" }, { kind = "laser" }, { kind = "infrared" } }
		local function round(night: boolean): string
			local mode, seen = "off", {}
			repeat
				mode = Lamps.next(lamps, mode, night)
				table.insert(seen, mode)
			until mode == "off"
			return table.concat(seen, " ")
		end
		assert(round(false) == "light laser both off")
		assert(round(true) == "infrared light laser both off")
		-- The tube swung up again with it still on.
		assert(Lamps.next(lamps, "infrared", false) == "off")
		-- The server knows it either way.
		assert(table.find(Lamps.modes(lamps), "infrared"))
		local usual, plain = Lamps.look("nothing"), Lamps.laser("nothing")
		for _, part in Parts.list do
			local points = part.points or {}
			assert(points.Light == nil or Lamps.look(part.id) ~= usual, `{part.id} looks like any light`)
			assert(points.Laser == nil or Lamps.laser(part.id) ~= plain, `{part.id} looks like any laser`)
		end
	end,
	["a full gun doesn't reload"] = function()
		local state = GunState.new(gun, 3)
		assert(GunState.startReload(gun, state, 0) == nil)
	end,
	["bullets drop like real ones"] = function()
		local bullet = Projectile.new(Vector3.zero, Vector3.new(0, 0, -1), gun.muzzleSpeed, gun.drag)
		while bullet.position.Z > -300 * 3.57 do
			Projectile.step(bullet, Projectile.STEP)
		end
		-- 5.56 from a carbine falls about 60 to 90 cm over 300 m.
		local drop = -bullet.position.Y / 3.57
		assert(drop > 0.5 and drop < 1, `{drop} m`)
	end,
	["small rounds lose their force soonest, and slow ones meet less air"] = function()
		local pdw, sniper = Guns.get("pdw57_gale"), Guns.get("b338_ridge")
		assert(Ballistics.speedAt(pdw, 1, 200) < Ballistics.speedAt(gun, 1, 200))
		assert(Ballistics.speedAt(gun, 1, 200) < Ballistics.speedAt(sniper, 1, 200))
		assert(Ballistics.drag(gun, 300 * 3.57) < Ballistics.drag(gun, 400 * 3.57))
	end,
	["one hit from a big sniper round is enough on a chest without armor"] = function()
		local chest = harness.shared("Health/Body").MAX.thorax
		for _, id in { "ammo_300wm_fmj", "ammo_300wm_ap", "ammo_338_fmj", "ammo_338_ap" } do
			local ammo = Items.get(id).ammo
			for _, any in Guns.list do
				if any.caliber == ammo.caliber then
					local left = Ballistics.damage(ammo.damage, Ballistics.speedAt(any, ammo.speed, 100))
					assert(left >= chest, `{id} from {any.id}: {left}`)
				end
			end
		end
	end,
	["a bullet flies the same whatever the server's frame rate"] = function()
		local a = Projectile.new(Vector3.zero, Vector3.new(0, 0, -1), 3000, gun.drag)
		local b = Projectile.new(Vector3.zero, Vector3.new(0, 0, -1), 3000, gun.drag)
		for _ = 1, 60 do
			Projectile.step(a, 1 / 60)
		end
		for _ = 1, 240 do
			Projectile.step(b, 1 / 240)
		end
		harness.near((a.position - b.position).Magnitude, 0, 1)
	end,
	["recoil climbs, stays small and is the same every time"] = function()
		for _, any in Guns.list do
			local up = 0
			for i = 1, any.magSize do
				local kick, again =
					Recoil.shot(any.recoil, i, 0, "stand"), Recoil.shot(any.recoil, i, 0, "stand")
				assert(kick.climb == again.climb and kick.side == again.side)
				assert(kick.climb > 0 and math.deg(kick.climb) < 6 and math.abs(math.deg(kick.side)) < 3)
				assert(Recoil.shot(any.recoil, i, 1, "stand").climb < kick.climb, "aiming steadies the gun")
				assert(
					Recoil.shot(any.recoil, i, 0, "prone").climb
						< Recoil.shot(any.recoil, i, 0, "crouch").climb
				)
				up += kick.climb
			end
			assert(math.deg(up) < 45)
		end
	end,
	["every gun with fitting data has its figures, and heavier guns kick less"] = function()
		local Data = harness.shared("Gunsmith/Data/Guns")
		local Figures = harness.shared("Guns/Figures")
		local Make = harness.shared("Guns/Make")
		local Points = harness.shared("Guns/Points")
		local Sounds = harness.shared("Guns/Sounds")
		for id, data in Data do
			local figures = assert(Figures[id], `{id} has no figures`)
			assert(Points[id] and Make.rounds[data.caliber] and Sounds.get(figures.sounds), id)
			assert(Guns.get(id), id)
		end
		local heavy = table.clone(Figures.ar556_sentry)
		heavy.weight *= 2
		local slow = Make.gun(gun.id, heavy, "556", "rifle", gun.rig)
		assert(slow.recoil.climb < gun.recoil.climb and slow.aimTime > gun.aimTime)
		assert(slow.heatUp < gun.heatUp, "more metal to heat up")
	end,
	["a slow round makes a silenced gun quieter, and only then"] = function()
		local quiet = table.clone(gun)
		quiet.loud = 0.3
		assert(Ballistics.loud(gun, 1) == 1 and Ballistics.loud(gun, 0.3) == 1)
		assert(Ballistics.loud(quiet, 1) == 0.3 and Ballistics.loud(quiet, 0.3) < 0.2)
		-- Every SUB round is slower than sound from every gun that takes it.
		for _, def in Items.list do
			for _, any in Guns.list do
				if def.ammo and string.find(def.id, "_sub") and def.ammo.caliber == any.caliber then
					local speed = any.muzzleSpeed * def.ammo.speed / Ballistics.STUDS
					assert(speed < 340, `{def.id} from {any.id}: {speed} m/s`)
				end
			end
		end
	end,
	["shells go in one at a time, and firing stops it"] = function()
		local pump = Guns.get("m12_harrow")
		local state = GunState.new(pump, 0)
		state.mag, state.chambered, state.loose = 0, false, 20
		local now = 100
		assert(GunState.startReload(pump, state, now).kind == "openEmpty")
		local function done(): string
			now = state.reload.endsAt
			return GunState.finishReload(pump, state, now)
		end
		assert(done() == "openEmpty" and state.reload.kind == "first")
		assert(not GunState.stop(pump, state, now), "the action is open")
		assert(done() == "first")
		assert(state.chambered and state.mag == 0 and state.loose == 19, "the first one is ready to fire")
		assert(done() == "round" and state.mag == 1)
		assert(GunState.stop(pump, state, now) and state.reload.kind == "close")
		assert(not GunState.stop(pump, state, now) and done() == "close" and state.reload == nil)
		assert(GunState.fire(pump, state, now))
		assert(GunState.blocked(pump, state, now + 0.3) == "cycling", "it has to be pumped first")
		GunState.startReload(pump, state, now + 5)
		while state.reload do
			done()
		end
		assert(state.mag == pump.inside and GunState.rounds(state) == 9 and state.loose == 10)
	end,
	["a speedloader fills an empty revolver at once, and no gun holds too much"] = function()
		local revolver = Guns.get("r357_lantern")
		local state = GunState.new(revolver, 0)
		assert(GunState.rounds(state) == 6 and not GunState.canReload(revolver, state))
		state.mag, state.chambered, state.loose, state.spares = 0, false, 3, { 6 }
		GunState.startReload(revolver, state, 0)
		local kinds = {}
		while state.reload do
			table.insert(kinds, GunState.finishReload(revolver, state, state.reload.endsAt))
		end
		assert(table.concat(kinds, " ") == "open clip close", table.concat(kinds, " "))
		assert(GunState.rounds(state) == 6 and state.loose == 3 and #state.spares == 0)
		for _, any in Guns.list do
			local full = GunState.rounds(GunState.new(any, 0))
			assert(full == any.magSize or full == any.magSize + 1, any.id)
		end
	end,
}
