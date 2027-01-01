--!strict
-- Every gun in the hands of somebody else, as numbers, for tools/gun-look/outside.py,
-- which looks for hands off the gun and guns inside bodies and gear:
--   lune run tools/preview/outside <out.jsonl> <first gun> <last gun> <random builds per gun>
-- One line for every gun, build and moment.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../../tests/harness")
local BodyMotion = harness.shared("View/BodyMotion")
local BodyPose = harness.shared("View/BodyPose")
local GunFit = harness.shared("Gunsmith/Fit")
local Fit = harness.shared("Wear/Fit")
local Guns = harness.shared("Guns")
local Gunsmith = harness.shared("Gunsmith")
local Inventory = harness.shared("Inventory")
local Movement = harness.shared("Movement")
local Parts = harness.shared("Gunsmith/Parts")
local Size = harness.shared("Guns/Size")
local Slung = harness.shared("Wear/Slung")
local Vector3 = harness.Vector3

local out = process.args[1]
local from, to = tonumber(process.args[2]) or 1, tonumber(process.args[3]) or #Guns.list
local mixed = tonumber(process.args[4]) or 1
local STEP = 1 / 60
local OUTFITS: { [string]: { string } } = {
	bare = { "uniform_combat_multi" },
	light = { "daypack", "helmet_miner", "rig_grimwald_t56", "vest_soft", "uniform_combat_multi" },
	heavy = {}, -- filled below: the thickest of everything
}

local count = 0
local function uid(): string
	count += 1
	return `o{count}`
end
local function numbers(frame: any): { number }
	local list = { frame:GetComponents() }
	for i, n in list do
		list[i] = math.round(n * 1e4) / 1e4
	end
	return list
end
local function v(p: any): { number }
	return { p.X, p.Y, p.Z }
end

-- What they do, as changes of what BodyMotion is asked for, and how long until the picture.
local WALK, RUN, SNEAK, CRAWL = Movement.WALK, Movement.SPRINT, Movement.CROUCH, Movement.PRONE
type Moment = { name: string, how: { [string]: any }, after: { number } }
local MOMENTS: { Moment } = {
	{ name = "stand", how = { low = true }, after = { 1 } },
	{ name = "aim", how = {}, after = { 1 } },
	{ name = "aim-up", how = { pitch = math.rad(35) }, after = { 1 } },
	{ name = "aim-down", how = { pitch = math.rad(-35) }, after = { 1 } },
	{ name = "walk", how = { low = true, ahead = WALK }, after = { 1, 1.2, 1.4 } },
	{ name = "walk-aim", how = { ahead = WALK }, after = { 1, 1.2, 1.4 } },
	{ name = "aside-aim", how = { side = WALK }, after = { 1, 1.25 } },
	{ name = "run", how = { low = true, ahead = RUN }, after = { 1, 1.1, 1.2, 1.3 } },
	{ name = "crouch", how = { low = true, crouch = 1 }, after = { 1 } },
	{ name = "crouch-aim", how = { crouch = 1 }, after = { 1 } },
	{ name = "sneak", how = { crouch = 1, low = true, ahead = SNEAK }, after = { 1, 1.3 } },
	{ name = "draw", how = {}, after = { 0.05, 0.13, 0.21, 0.29, 0.37 } },
	{ name = "draw-low", how = { low = true }, after = { 0.05, 0.13, 0.21, 0.29, 0.37 } },
	{ name = "lean-left", how = { lean = -1 }, after = { 1 } },
	{ name = "lean-right", how = { lean = 1 }, after = { 1 } },
	{ name = "lie", how = { prone = true }, after = { 1.5 } },
	{ name = "lie-up", how = { prone = true, pitch = math.rad(20) }, after = { 1.5 } },
	{ name = "crawl", how = { prone = true, ahead = CRAWL }, after = { 1.5, 1.9 } },
}

local lines: { string } = {}
local function sample(gun: any, name: string, how: { [string]: any }, after: { number }, keep: (any) -> ())
	local motion = BodyMotion.new()
	local reload: string?, began = nil, 0
	local last: any
	local function run(till: number)
		while motion.now < till do
			last = BodyMotion.step(motion, {
				velocity = Vector3.new(how.side or 0, 0, -(how.ahead or 0)),
				turned = 0,
				crouch = how.crouch or 0,
				prone = how.prone == true,
				lean = how.lean or 0,
				aside = 0,
				pitch = how.pitch or 0,
				gun = gun,
				low = how.low == true,
				reload = reload,
				stow = false,
			}, STEP)
		end
	end
	if how.reload then
		run(1)
		reload, began = how.reload, 1
	end
	for _, seconds in after do
		run(if how.reload then began + seconds else seconds)
		local placed = BodyPose.parts(last)
		local body: { [string]: any } = {}
		for part, at in placed do
			body[part] = numbers(at)
		end
		keep({
			moment = name,
			at = math.round(seconds * 100) / 100,
			pitch = how.pitch or 0,
			body = body,
			gun = if last.gun then numbers(placed.UpperTorso * last.gun) else nil,
			magazine = if last.held and last.held.magazine
				then numbers(placed.UpperTorso * last.held.magazine)
				else nil,
			held = last.held ~= nil,
		})
	end
end

local function dump(item: any, build: string)
	local built = Gunsmith.gun(item)
	if built == nil then
		return
	end
	local gun = Size.gun(built)
	local rig = gun.rig
	local row: any = {
		gun = item.id,
		build = build,
		hold = gun.hold,
		scale = Size.SCALE,
		grip = v(rig.points.PistolGrip),
		muzzle = v(rig.points.Muzzle),
		well = if rig.grips.magazine then v(rig.grips.magazine) else nil,
		lo = v(rig.min),
		hi = v(rig.max),
		moments = {},
		hung = {},
	}
	for _, moment in MOMENTS do
		sample(gun, moment.name, moment.how, moment.after, function(seen)
			table.insert(row.moments, seen)
		end)
	end
	for kind, time in gun.reloadTime do
		local after = {}
		for i = 1, 5 do
			after[i] = time * (i - 0.5) / 5
		end
		for _, prone in { false, true } do
			sample(
				gun,
				(if prone then "lie-" else "") .. "reload-" .. kind,
				{ reload = kind, prone = prone },
				after,
				function(seen)
					table.insert(row.moments, seen)
				end
			)
		end
	end
	for outfit, worn in OUTFITS do
		row.hung[outfit] = {}
		for i, place in Slung.places(worn, { gun, gun }) do
			row.hung[outfit][i] = { body = place.body, at = numbers(place.at) }
		end
	end
	local layout = Gunsmith.layout(item)
	row.own, row.parts = {}, {}
	for mesh, frame in layout.own do
		row.own[mesh] = if frame then numbers(frame) else false
	end
	for i, on in layout.parts do
		local without = {}
		for mesh in on.without do
			table.insert(without, mesh)
		end
		row.parts[i] = {
			id = on.id,
			kind = on.kind,
			path = on.path,
			frame = numbers(on.frame),
			without = without,
			stretch = on.stretch,
		}
	end
	table.insert(lines, serde.encode("json", row))
end

local function thickest(starts: string)
	local best, most = nil, 0
	for _, item in harness.shared("Items").list do
		if string.sub(item.id, 1, #starts) == starts then
			local size = 0
			local ok, placed = pcall(Fit.solve, { item.id }, {})
			for _, piece in if ok then placed else {} do
				size = math.max(size, piece.size.X * piece.size.Y * piece.size.Z)
			end
			if size > most then
				best, most = item.id, size
			end
		end
	end
	if best then
		table.insert(OUTFITS.heavy, best)
	end
end
for _, starts in { "pack_", "vest_", "helmet_", "rig_", "uniform_" } do
	thickest(starts)
end

local worn: any = {}
for outfit, items in OUTFITS do
	worn[outfit] = { items = items, pieces = {} }
	for _, piece in Fit.solve(items, {}) do
		table.insert(worn[outfit].pieces, {
			item = piece.item,
			name = piece.name,
			body = piece.body,
			at = numbers(piece.offset),
			size = v(piece.size),
		})
	end
end
if from == 1 then
	fs.writeFile(out .. ".worn", serde.encode("json", worn))
end

for i, base in Guns.list do
	if i < from or i > to then
		continue
	end
	local gun = Inventory.new(base.id, uid())
	Gunsmith.factory(gun, uid)
	dump(gun, "factory")
	math.randomseed(i)
	for n = 1, mixed do
		local new = serde.decode("json", serde.encode("json", gun))
		for _ = 1, math.random(8, 22) do
			local spots = GunFit.spots(new)
			local spot = spots[math.random(1, #spots)]
			local fitting = {}
			for _, part in Parts.list do
				if not spot.closed and GunFit.fits(base.id, spot.slot, part.id) then
					table.insert(fitting, part.id)
				end
			end
			if #fitting > 0 then
				Gunsmith.swap(
					new,
					spot.holder.uid,
					spot.slot.name,
					Inventory.new(fitting[math.random(1, #fitting)], uid())
				)
			end
		end
		dump(new, `mixed {n}`)
	end
end
fs.writeFile(out, table.concat(lines, "\n") .. "\n")
print(#lines)
