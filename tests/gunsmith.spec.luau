--!strict
local harness = require("./harness")
local Build = harness.shared("Gunsmith/Build")
local Data = harness.shared("Gunsmith/Data/Guns")
local Fit = harness.shared("Gunsmith/Fit")
local Guns = harness.shared("Guns")
local Numbers = harness.shared("Gunsmith/Numbers")
local Parts = harness.shared("Gunsmith/Parts")

local count = 0
local function uid(): string
	count += 1
	return `u{count}`
end

local function new(id: string, factory: boolean?): any
	local gun = { uid = uid(), id = id }
	if factory ~= false then
		Fit.factory(gun, uid)
	end
	return gun
end

local function holder(gun: any, path: string): (any, string)
	local names = string.split(path, "/")
	local at = gun
	for i = 1, #names - 1 do
		at = at.parts[names[i]]
	end
	return at, names[#names]
end

-- Puts a part on by path; returns the old part and the problem.
local function put(gun: any, path: string, id: string?): (any, string?, any, any)
	local at, slot = holder(gun, path)
	return Fit.swap(gun, at.uid, slot, if id then { uid = uid(), id = id } else nil)
end

local function must(gun: any, path: string, id: string?): any
	local old, problem, about, other = put(gun, path, id)
	assert(
		problem == nil,
		`{path} {id}: {problem} ({if about then about.id else ""}, {if other then other.id else ""})`
	)
	return old
end

local function on(gun: any, path: string): string?
	local at, slot = holder(gun, path)
	return at.parts and at.parts[slot] and at.parts[slot].id
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end

return {
	["nothing goes on another one of itself"] = function()
		for _, part in Parts.list do
			for _, slot in part.slots or {} do
				for _, gun in Guns.list do
					assert(not Fit.fits(gun.id, slot, part.id), `{part.id} on {part.id}`)
				end
			end
		end
	end,
	["every foregrip was measured, and every caliber a barrel has is a real round"] = function()
		for _, part in harness.shared("Gunsmith/Parts").list do
			if part.kind == "foregrip" and part.id ~= "grip_shrike" then -- it has no model
				assert(
					harness.shared("Gunsmith/Shapes").holds[part.id],
					`run tools/holds/parts.py for {part.id}`
				)
			end
			local caliber = (part :: any).caliber
			assert(caliber == nil or harness.shared("Guns/Make").rounds[caliber], `{part.id}: {caliber}`)
		end
	end,
	["every part has numbers, a name and a place on some gun"] = function()
		local used: { [string]: boolean } = {}
		for _, data in Data do
			local queue = table.clone(data.slots)
			local seen: { [string]: boolean } = {}
			while #queue > 0 do
				local slot = table.remove(queue)
				for _, part in Parts.list do
					if not seen[part.id] and Fit.suits(data, slot, part) == nil then
						seen[part.id], used[part.id] = true, true
						for _, child in part.slots or {} do
							table.insert(queue, child)
						end
					end
				end
			end
		end
		for _, part in Parts.list do
			assert(Numbers[part.id], `{part.id}: no numbers`)
			assert(Numbers[part.id].kg > 0 and Numbers[part.id].price > 0, part.id)
			assert(#part.short > 0 and #part.short <= 13, `{part.id}: label "{part.short}"`)
			local own = part.kind == "magazine" and Guns.get(part.guns[1])
			assert(used[part.id] or not part.made or own and own.inside, `{part.id} fits no gun`)
		end
		for id in Numbers do
			assert(Parts.get(id), `numbers for {id}, which isn't a part`)
		end
	end,
	["rules only talk about parts that exist"] = function()
		for _, part in Parts.list do
			for _, list in { part.blocks or {}, part.needs or {} } do
				for _, rule in list do
					assert(string.match(rule, "^[@#]") or Parts.get(rule), `{part.id}: {rule}`)
				end
			end
		end
	end,
	["irons that are modelled flat stand up when there is nothing else to aim with"] = function()
		local gun = new("bg50_colossus")
		gun.parts.optic = nil
		local function standing(): boolean
			for _, part in Build.layout(gun).parts do
				if part.kind == "irons" then
					return true
				end
			end
			return false
		end
		assert(standing() and Build.gun(gun).ring)
		assert(gun.parts.irons == nil, "the item itself stays as it was")
		gun.parts.optic = { uid = "glass", id = "optic_dot_micro" }
		assert(not standing(), "flat under a scope")
	end,

	["a dot on a pistol's slide or plate is what one aims through"] = function()
		local count = 0
		for _, base in Guns.list do
			local bare = new(base.id)
			for _, spot in Fit.spots(bare) do
				for _, holder in Parts.list do
					local dot = nil
					for _, slot in holder.slots or {} do
						dot = dot or (if slot.name == "dot" and holder.kind ~= "optic" then slot else nil)
					end
					if dot == nil or spot.closed or not Fit.fits(base.id, spot.slot, holder.id) then
						continue
					end
					local gun = new(base.id)
					gun.parts = gun.parts or {}
					local plate: any = { uid = "plate", id = holder.id, parts = {} }
					for _, part in Parts.list do
						if part.kind == "optic" and Fit.fits(base.id, dot, part.id) then
							plate.parts.dot = { uid = "glass", id = part.id }
							break
						end
					end
					if
						spot.holder.uid == bare.uid
						and plate.parts.dot
						and not string.find(spot.slot.name, "offset")
					then
						(gun.parts :: any)[spot.slot.name] = plate
						local built = Build.gun(gun)
						if built then
							assert(built.optic, `{base.id}: {plate.parts.dot.id} on {holder.id} isn't used`)
							count += 1
						end
					end
				end
			end
		end
		assert(count > 10, count)
	end,

	["every gun leaves the factory whole"] = function()
		for id, data in Data do
			local gun = new(id)
			local problem, part, other = Fit.fault(gun)
			assert(
				problem == nil,
				`{id}: {problem} {if part then part.id else ""} {if other then other.id else ""}`
			)
			assert(#Fit.missing(gun) == 0, `{id}: misses {#Fit.missing(gun)}`)
			for path, part in data.factory do
				assert(on(gun, path) == part, `{id}: {path}`)
			end
			-- And then it is exactly the gun it was.
			for key, value in Build.change(gun) do
				assert(value == 0, `{id}: {key} {value}`)
			end
			-- Only irons that are modelled flat stand up, as a pair of their own.
			local layout = Build.layout(gun)
			local standing = #layout.parts == 1
			for mesh, frame in layout.own do
				if standing and string.find(mesh, "^Sight") then
					assert(frame == false, `{id}: {mesh} is there twice`)
				else
					assert(frame ~= false and frame.Position.Magnitude < 1e-4, `{id}: {mesh} isn't at home`)
				end
			end
			if not standing then
				local rig, plain = (Build.gun(gun) :: any).rig, Guns.get(id).rig
				for _, point in { "RearAperture", "FrontPost" } do
					local off = (rig.points[point] - plain.points[point]).Magnitude
					assert(off < 0.01, `{id}: its own {point} is {off} studs off`)
				end
			end
			assert(#layout.parts == 0 or standing and layout.parts[1].id == "irons_fold_poly", id)
		end
	end,
	["a part only goes where it belongs"] = function()
		local gun = new("ar556_sentry")
		local _, problem = put(gun, "stock", "stock_vk_wood")
		assert(problem == "slot", problem)
		_, problem = put(gun, "stock", "grip_vert_post")
		assert(problem == "slot", problem)
		_, problem = put(gun, "nowhere", "stock_ar_lock")
		assert(problem == "slot", problem)
		_, problem = put(gun, "handguard/left", "grip_vert_post")
		assert(problem == "slot", "no foregrip on the side")
		assert(on(gun, "stock") == "stock_sentry_std" and on(gun, "handguard/left") == nil)
		local old = must(gun, "stock", "stock_ar_lock")
		assert(old.id == "stock_sentry_std" and on(gun, "stock") == "stock_ar_lock")
	end,
	["big scopes stay off pistols"] = function()
		local pistol = Data.p9c_ember
		local slot = { name = "x", kinds = { "optic" }, codes = { "RAIL" }, at = nil }
		assert(Fit.suits(pistol, slot, Parts.get("optic_lpvo_8")) == "class")
		assert(Fit.suits(Data.ar556_sentry, slot, Parts.get("optic_lpvo_8")) == nil)
		assert(Fit.suits(Data.ar556_sentry, slot, Parts.get("optic_25x_farwatch")) == "class")
		assert(Fit.suits(Data.sr308_longrun, slot, Parts.get("optic_25x_farwatch")) == nil)
	end,
	["parts bring places of their own, as deep as you like"] = function()
		local gun = new("ar556_sentry")
		must(gun, "barrel", "barrel_sentry_16")
		must(gun, "barrel/gasblock", "gas_sentry_low")
		must(gun, "handguard", "hg_sentry_mlok")
		must(gun, "handguard/bottom", "rail_seg_short")
		must(gun, "handguard/bottom/rail", "grip_vert_post")
		must(gun, "stock/buttpad", nil)
		must(gun, "optic", "mount_riser_tall")
		must(gun, "optic/optic", "optic_dot_micro")
		assert(Fit.fault(gun) == nil)
		-- The rail comes off with everything on it.
		local old = must(gun, "handguard/bottom", nil)
		assert(old.parts.rail.id == "grip_vert_post")
	end,
	["parts in each other's way are refused, and it says which"] = function()
		local gun = new("ar556_sentry")
		local _, problem, about, other = put(gun, "barrel", "barrel_sentry_7")
		assert(problem == "blocked" and about.id == "barrel_sentry_7", problem)
		assert(other.id == "gas_sentry_post" or other.id == "hg_sentry_std", other.id)
		_, problem, about, other = put(gun, "handguard", "hg_sentry_mlok")
		assert(problem == "blocked" or problem == "needs", problem)
		assert(about.id == "hg_sentry_mlok" or other.id == "hg_sentry_mlok")
		assert(on(gun, "handguard") == "hg_sentry_std" and on(gun, "barrel") == nil)
	end,
	["a part that others need can't just come off"] = function()
		local gun = new("ar556_sentry")
		must(gun, "optic", "optic_dot_tube")
		must(gun, "magnifier", "optic_mag_3x")
		local _, problem, about = put(gun, "optic", nil)
		assert(problem == "needs" and about.id == "optic_mag_3x", problem)
		must(gun, "magnifier", nil)
		must(gun, "optic", nil)
		_, problem = put(gun, "magnifier", "optic_mag_3x")
		assert(problem == "needs", problem)
	end,
	["what is on a part moves to the new one where it fits"] = function()
		local gun = new("ar556_sentry")
		must(gun, "handguard/bottom", "grip_vert_post")
		must(gun, "handguard/left", "tac_laser")
		local old = must(gun, "handguard", "hg_sentry_round")
		assert(old.id == "hg_sentry_std")
		local moved = on(gun, "handguard/bottom")
		assert(moved == nil or moved == "grip_vert_post")
		local kept = 0
		for _, item in { old, gun.parts.handguard } do
			for _ in item.parts or {} do
				kept += 1
			end
		end
		assert(kept == 2, "nothing gets lost")
	end,
	["a new barrel brings its own muzzle"] = function()
		local gun = new("ar556_sentry")
		must(gun, "barrel", "barrel_sentry_16")
		assert(on(gun, "barrel/muzzle") == "fh_cage" and on(gun, "muzzle") == nil, "the old hider moves over")
		local _, problem = put(gun, "muzzle", "fh_cage")
		assert(problem == "covered", problem)
		must(gun, "barrel/muzzle", "supp_556")
		local old = must(gun, "barrel", nil)
		assert(on(gun, "muzzle") == "supp_556" and old.parts.muzzle == nil, "and back")
	end,
	["a gun without a part it needs doesn't fire"] = function()
		local gun = new("ar556_sentry")
		assert(Build.gun(gun) ~= nil)
		must(gun, "pistolgrip", nil)
		assert(Fit.missing(gun)[1].name == "pistolgrip")
		assert(Build.gun(gun) == nil)
		must(gun, "pistolgrip", "pg_sentry_ergo")
		must(gun, "stock", nil)
		assert(Build.gun(gun) ~= nil, "it fires without a stock, only worse")
	end,
	["parts can't be put on themselves"] = function()
		local gun = new("ar556_sentry")
		local guard = gun.parts.handguard
		local _, problem = Fit.swap(gun, guard.uid, "bottom", guard)
		assert(problem == "slot", problem)
		assert(gun.parts.handguard == guard)
	end,
	["choices are the parts that go there, with the reason when not yet"] = function()
		local gun = new("ar556_sentry")
		local stocks = Fit.choices(gun, gun.uid, "stock")
		assert(#stocks > 10, `{#stocks}`)
		for _, choice in stocks do
			assert(choice.part.kind == "stock" and choice.problem == nil, choice.part.id)
		end
		local later = 0
		for _, choice in Fit.choices(gun, gun.uid, "handguard") do
			if choice.problem then
				later += 1
				assert(choice.other, choice.part.id)
			end
		end
		assert(later > 0)
		assert(on(gun, "stock") == "stock_sentry_std", "looking changes nothing")
	end,
	["the factory gun shoots like the gun in the list"] = function()
		for _, base in Guns.list do
			local gun = Build.gun(new(base.id))
			for _, key in { "muzzleSpeed", "spread", "aimTime", "aimZoom", "caliber" } do
				assert(gun[key] == base[key], key)
			end
			assert(gun.loud == (base.loud or 1) and gun.recoil.climb == base.recoil.climb, base.id)
			assert((gun.rig.points.Muzzle - base.rig.points.Muzzle).Magnitude < 1e-3, base.id)
			assert(gun.reloadTime.empty == base.reloadTime.empty)
		end
	end,
	["parts change the gun the way they should"] = function()
		local plain = Build.gun(new("ar556_sentry"))
		local gun = new("ar556_sentry")
		must(gun, "muzzle", "supp_556")
		local quiet = Build.gun(gun)
		assert(quiet.loud < 0.5 and quiet.recoil.climb < plain.recoil.climb)
		assert(quiet.aimTime > plain.aimTime, "it's longer and heavier")
		assert(quiet.rig.points.Muzzle.Z < plain.rig.points.Muzzle.Z - 0.1, "the muzzle is further out")
		assert(plain.loud == 1, "the gun in the list isn't touched")
		must(gun, "muzzle", nil)
		must(gun, "barrel", "barrel_sentry_16")
		must(gun, "barrel", "barrel_sentry_18")
		local long = Build.gun(gun)
		assert(long.muzzleSpeed > plain.muzzleSpeed and long.spread < plain.spread)
		assert(long.rig.points.Muzzle.Z < plain.rig.points.Mount_muzzle.Z)
		must(gun, "handguard/bottom", "grip_vert_post")
		local held = Build.gun(gun)
		assert(held.recoil.climb < long.recoil.climb)
		assert(not near(held.rig.points.Handguard.Z, long.rig.points.Handguard.Z))
		must(gun, "optic", "optic_4x_tube")
		local scoped = Build.gun(gun)
		assert(near(scoped.aimZoom * 4, plain.aimZoom) and scoped.aimTime > held.aimTime)
		assert(scoped.rig.points.RearAperture.Y > plain.rig.points.RearAperture.Y - 0.05)
		must(gun, "stock", nil)
		assert(Build.gun(gun).recoil.climb > scoped.recoil.climb * 1.2)
	end,
	["a sight turns as far as its name says"] = function()
		local Fit, Items, Numbers, Scope =
			harness.shared("Gunsmith/Fit"),
			harness.shared("Items"),
			harness.shared("Gunsmith/Numbers"),
			harness.shared("Guns/Scope")
		local turning = 0
		for id in Numbers do
			local name = if Items.get(id) then Items.get(id).name else ""
			local least, most = string.match(name, "([%d%.]+)[%-/]([%d%.]+)x")
			local range = Fit.magnifies(id)
			assert((range ~= nil) == (least ~= nil and string.sub(id, 1, 6) == "optic_"), `{id}: {name}`)
			if range then
				turning += 1
				assert(range.least == tonumber(least) and range.most == tonumber(most), id)
				local now, clicks = range.least, 0
				while now < range.most and clicks < 20 do
					local new = Scope.turned(range, now, 1)
					assert(new > now * 1.1, `{id} hardly turns at {now}`)
					now, clicks = new, clicks + 1
				end
				assert(now == range.most and clicks <= 10 and (clicks == 1) == range.lever, `{id}: {clicks}`)
				for _ = 1, clicks + 1 do
					now = Scope.turned(range, now, -1)
				end
				assert(now == range.least, id)
			end
		end
		assert(turning == 11, turning)
		local shown = 1
		for _ = 1, 60 do
			shown = Scope.follow(shown, 8, 1 / 60)
		end
		assert(shown == 8, shown)
	end,
	["no mix of parts makes nonsense numbers"] = function()
		local seed = 7
		local function random(n: number): number
			seed = (seed * 48271) % 2147483647
			return seed % n + 1
		end
		for _ = 1, 25 do
			local gun = new("ar556_sentry")
			for _ = 1, 25 do
				local spots = Fit.spots(gun)
				local spot = spots[random(#spots)]
				local choices = Fit.choices(gun, spot.holder.uid, spot.slot.name)
				if #choices > 0 then
					local choice = choices[random(#choices)]
					local _, problem =
						Fit.swap(gun, spot.holder.uid, spot.slot.name, { uid = uid(), id = choice.part.id })
					assert(problem == choice.problem, `{choice.part.id}: {problem} but said {choice.problem}`)
				end
				assert(Fit.fault(gun) == nil)
			end
			local built = Build.gun(gun)
			if built then
				assert(built.aimTime > 0.1 and built.aimTime < 1.2, `{built.aimTime}`)
				assert(built.recoil.climb > 0.1 and built.recoil.climb < 1, `{built.recoil.climb}`)
				assert(built.muzzleSpeed > 2000 and built.muzzleSpeed < 4000, `{built.muzzleSpeed}`)
				assert(built.loud >= 0.15 and built.loud < 1.6 and built.spread > 0.005)
			end
		end
	end,
	["pieces sit where the parts are"] = function()
		local gun = new("ar556_sentry")
		must(gun, "barrel", "barrel_sentry_16")
		must(gun, "stock", "stock_sentry_mod")
		local layout = Build.layout(gun)
		assert(layout.own.Barrel == false and layout.own.Stock_Poly == false)
		assert(layout.own.Muzzle.Position.Z < -0.05, "the flash hider moved out with the longer barrel")
		assert(layout.own.Handguard.Position.Magnitude < 1e-6)
		local shown: { [string]: any } = {}
		for _, part in layout.parts do
			shown[part.id] = part.frame
		end
		assert(shown.barrel_sentry_16 and shown.stock_sentry_mod)
		assert(near(shown.stock_sentry_mod.Position.X, 0) and shown.stock_sentry_mod.Position.Z > 0.4)
	end,
	["a scope sits in rings by its tube, without its own base"] = function()
		local gun = new("sr308_longrun")
		must(gun, "optic", "mount_cantilever")
		must(gun, "optic/optic", "optic_lpvo_8")
		local ring, scope
		for _, spot in Fit.spots(gun) do
			if spot.path == "optic/optic" then
				ring, scope = spot.slot, spot
			end
		end
		local eye = Parts.get("optic_lpvo_8").points.EyeRear
		local mount = Fit.spot(gun, gun.uid, "optic").frame
		assert(math.abs((scope.frame * eye).Y - (mount * ring.at).Y) < 1e-4)
		for _, part in Build.layout(gun).parts do
			assert(part.without.Mount_Rail == (if part.id == "optic_lpvo_8" then true else nil), part.id)
		end
		-- Without a tube it doesn't go in.
		local _, problem = put(gun, "optic/optic", "optic_dot_micro")
		assert(problem == "slot", problem)
	end,
	["sights on one rail make room for each other"] = function()
		local gun = new("sr308_longrun")
		must(gun, "optic", "optic_holo_box")
		local before = Fit.spot(gun, gun.uid, "optic").frame.Position.Z
		must(gun, "magnifier", "optic_mag_3x")
		local optic, magnifier = Fit.spot(gun, gun.uid, "optic"), Fit.spot(gun, gun.uid, "magnifier")
		assert(optic.frame.Position.Z < before, "the sight moved forward")
		local back = optic.frame.Position.Z + optic.part.foot[1]
		assert(magnifier.frame.Position.Z + magnifier.part.foot[2] >= back - 1e-4, "they don't touch")
		-- With folding sights at both ends it gets too tight.
		local _, problem = put(gun, "irons", "irons_fold_poly")
		assert(problem == "room", problem)
	end,
	["folding sights stand at the ends of the rail"] = function()
		local gun = new("ar556_sentry")
		must(gun, "irons", "irons_fold_poly")
		local spot = Fit.spot(gun, gun.uid, "irons")
		local points = Build.gun(gun).rig.points
		local rail = Fit.spot(gun, gun.uid, "optic").slot.rail
		local apart = points.RearAperture.Z - points.FrontPost.Z
		assert(spot.stretch > 0 and apart > 0.4 and apart < rail[1] - rail[2], `{apart}`)
	end,
	["a new pad takes the place of the old one"] = function()
		local gun = new("ar556_sentry")
		must(gun, "stock/buttpad", "pad_slim")
		assert(Build.layout(gun).own.Pad_Rubber == false)
		must(gun, "stock/buttpad", nil)
		must(gun, "stock", "stock_ar_lite")
		must(gun, "stock/buttpad", "pad_slim")
		local without
		for _, part in Build.layout(gun).parts do
			without = if part.id == "stock_ar_lite" then part.without else without
		end
		assert(without.Pad_Rubber)
	end,
	["a spot measured on one gun isn't used on another"] = function()
		local grip = Parts.get("pg_sentry_ergo")
		for _, id in { "ar556_sentry", "kx556_vigil" } do
			local gun = new(id)
			must(gun, "pistolgrip", grip.id)
			local spot = Fit.spot(gun, gun.uid, "pistolgrip")
			local there = table.find(grip.placeOn, id) and grip.place or spot.slot.at
			assert((spot.frame.Position - there).Magnitude < 1e-6, id)
		end
		assert(table.find(grip.placeOn, "kx556_vigil") == nil)
	end,
	["a gun without a stock tube gets one with a stock that needs it"] = function()
		local function tube(id: string, stock: string?): boolean
			local gun = new(id)
			if stock then
				must(gun, "stock", stock)
			end
			for _, part in Build.layout(gun).parts do
				if part.kind == "tube" then
					return part.frame == Fit.spot(gun, gun.uid, "stock").frame
				end
			end
			return false
		end
		assert(tube("sr308_longrun", "stock_ar_lite") and tube("dw28_marshal", "stock_ar_lite"))
		assert(not tube("sr308_longrun") and not tube("dw28_marshal"), "their own stocks reach the receiver")
		assert(not tube("sr308_longrun", "stock_ar_fixed") and not tube("ar556_sentry", "stock_ar_lite"))
	end,
	["a part without a model only goes on guns that show it"] = function()
		for _, part in Parts.list do
			for id, data in Data do
				for _, slot in data.slots do
					if not part.made and data.art[part.id] == nil then
						assert(Fit.suits(data, slot, part) ~= nil, `{part.id} on {id}`)
					end
				end
			end
		end
	end,
	["a new piece takes along only what it replaces"] = function()
		local function own(id: string, path: string, part: string): { [string]: any }
			local gun = new(id)
			must(gun, path, part)
			return Build.layout(gun).own
		end
		-- These lost their whole body, or what they're held by.
		assert(own("t9_hornet", "receiver", "recv_hornet_rail").Receiver ~= false, "only a rail on top")
		-- These kept a front sight hanging in the air.
		for _, one in
			{
				{ "vp54_thresher", "barrel", "barrel_vp54_short" },
				{ "hn16_meridian", "rail_ext", "hg_meridian_ext" },
			}
		do
			assert(own(one[1], one[2], one[3]).SightFront == false, one[3])
		end
	end,
	["a magnifier stands behind a sight as high as itself"] = function()
		local gun = new("sr308_longrun")
		must(gun, "optic", "optic_dot_micro")
		must(gun, "magnifier", "optic_mag_3x")
		local _, problem, _, other = put(gun, "optic", "optic_dot_patrol")
		assert(problem == "blocked", `{problem}`)
		assert(other ~= nil)
		must(gun, "magnifier", nil)
		must(gun, "optic", "optic_dot_patrol")
		_, problem = put(gun, "magnifier", "optic_mag_3x")
		assert(problem == "blocked", `{problem}`)
		-- On the swing base it's as high as that one.
		must(gun, "magnifier", "mount_swing")
		must(gun, "magnifier/magnifier", "optic_mag_3x")
	end,
	["folding sights lie flat under a sight"] = function()
		local function shown(gun: any): boolean
			for _, part in Build.layout(gun).parts do
				if part.id == "irons_fold_poly" then
					return true
				end
			end
			return false
		end
		local gun = new("sr308_longrun")
		must(gun, "irons", "irons_fold_poly")
		assert(shown(gun))
		must(gun, "optic", "optic_dot_micro")
		assert(not shown(gun))
		must(gun, "optic", nil)
		assert(shown(gun))
	end,
	["one always aims from a rear sight to a front sight before it"] = function()
		for _, base in Guns.list do
			local whole = new(base.id)
			for _, slot in Data[base.id].slots do
				for _, part in Parts.list do
					if not Fit.fits(base.id, slot, part.id) then
						continue
					end
					local gun = new(base.id)
					local _, problem = put(gun, slot.name, part.id)
					local built = problem == nil and Build.gun(gun)
					if built then
						local points = built.rig.points
						local name = `{base.id} {slot.name} {part.id}`
						assert(points.FrontPost.Z < points.RearAperture.Z, name)
						if part.kind == "barrel" or part.kind == "slide" then
							local before = (Build.gun(whole) :: any).rig.points
							local tip = points.FrontPost.Z - points.Muzzle.Z
							assert(
								tip > -0.02 or before.FrontPost.Z < before.Muzzle.Z,
								`{name}: sight past the muzzle {tip}`
							)
						end
					end
				end
			end
		end
	end,
}
