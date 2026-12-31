--!strict
-- Hands must touch what they hold, on every gun in every pose. The guns are what
-- tools/holds/grips.py measured of the models, so a new gun can't float.
local harness = require("./harness")
local moments = require("../tools/holds/moments")
local Grenades = harness.shared("Grenades")
local GunParts = harness.shared("View/GunParts")
local GunPose = harness.shared("View/GunPose")
local Guns = harness.shared("Guns")
local Items = harness.shared("Items")
local Melee = harness.shared("Melee")
local Size = harness.shared("Guns/Size")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local GAP = 0.08 -- studs; the real shapes are a bit thicker than what is measured here
local HAND = { ["first person"] = 0.35, soldier = 0.45 } -- how much of the arm's end is the hand
-- How far from the middle of the hand: 1 is flush with its side. Seen from
-- outside a gun lies on top of the hand.
local MIDDLE = { ["first person"] = 0.65, soldier = 0.92 }
local BESIDE = 0.95 -- the other hand on a pistol, beside the one that fires

local function cframe(numbers: { number }): any
	return CFrame.new(table.unpack(numbers))
end

local function line(from: any, to: any): { any }
	local points = {}
	for i = 0, 10 do
		table.insert(points, from:Lerp(to, i / 10))
	end
	return points
end

-- Points all through a box.
local function box(low: any, high: any): { any }
	local points = {}
	local size = high - low
	for x = 0, 1, 0.5 do
		for y = 0, 1, 0.125 do
			for z = 0, 1, 0.25 do
				table.insert(points, low + size * Vector3.new(x, y, z))
			end
		end
	end
	return points
end

-- The thinnest pistol grip there is, around its point.
local GRIP = Vector3.new(0.045, 0.1, 0.1)

-- What there is of a gun around the hole its rounds go in.
local AROUND = Vector3.new(0.08, 0.14, 0.2)

-- The points a hand should be at in this pose, in the gun's own space.
local function held(gun: any, frame: any, side: string, on: string?): { any }
	local rig, name = gun.rig, frame.name
	local grips = rig.grips
	local function moved(part: string, points: { any }): { any }
		local at = frame.parts and frame.parts[part]
		local list = {}
		for _, point in points do
			table.insert(list, if at then cframe(at) * point else point)
		end
		return list
	end
	local function place(word: string): boolean
		return string.find(name, word, 1, true) ~= nil
	end
	local function handle(): { any }
		return moved(grips.pulled, { grips.handle })
	end
	local grip = rig.points.PistolGrip
	-- For a look at some guns the hand stays off the rounds.
	local shows = gun.reload == "topMagazine" or gun.reloadTime.loaded == nil
	local look = name == "look at magazine"
		and not (shows and gun.reload ~= "tube" and gun.reload ~= "pumpTube")
	if on and on == grips.pulled then
		return handle()
	elseif side == "right" then
		return box(grip - GRIP, grip + GRIP)
	elseif place("boltCatch") then
		return { GunPose.boltCatch(rig) }
	elseif on == "Cylinder" then
		local wheel = rig.pivots.Cylinder
		return moved("Cylinder", box(wheel - Vector3.new(0.1, 0.1, 0.3), wheel + Vector3.new(0.1, 0.1, 0.12)))
	elseif gun.reload == "breakOpen" and (place("port") or place("pushed")) then
		return moved("Barrel", box(rig.points.Port - AROUND, rig.points.Port + AROUND))
	elseif place("cover") and gun.drill.latch then
		-- Thrown open, it swings on without the hand.
		local points = {}
		for i = 0, 6 do
			-- Anywhere along its left side.
			for k = 0, 5 do
				local along = gun.drill.latch:Lerp(gun.drill.hinge, k / 5) - Vector3.new(0.06, 0, 0)
				table.insert(points, GunParts.hinged(gun, i * 0.05) * along)
			end
		end
		return points
	elseif place("cover") or place("tray") or place("release") or place("charge") then
		return box(rig.points.Port - AROUND, rig.points.Port + AROUND)
	elseif
		grips.magazine and (on == "Magazine" or look or place("seated"))
		or (frame.view == "soldier" and place("reload") and grips.magazine)
	then
		local foot = grips.magazine
		local points = box(foot - Vector3.new(0, 0, 0.05), Vector3.new(-foot.X, foot.Y + 0.15, foot.Z + 0.05))
		if frame.magazine then
			for i, point in points do
				points[i] = cframe(frame.item):Inverse() * (cframe(frame.magazine) * point)
			end
		end
		return points
	elseif
		place("port")
		or place("pushed")
		or place("seated")
		or look
		or place("reload") and frame.view == "soldier"
	then
		local port = rig.pivots.LoadingPort or rig.pivots.Cylinder or rig.points.Port
		return box(port - AROUND, port + AROUND)
	elseif gun.hold == "pistol" then
		return box(grip - GRIP, grip + GRIP)
	end
	local points = {}
	for i = 2, #grips.under do
		table.move(line(grips.under[i - 1], grips.under[i]), 1, 11, #points + 1, points)
	end
	points = if #points > 0 then points else grips.under
	return if name == "pump"
		then moved("Pump", points)
		elseif gun.reload == "breakOpen" then moved("Barrel", points)
		else points
end

-- The same as measure() in tools/holds/touch.py: air, and how far off the middle.
local function measure(points: { any }, hand: any, view: string): (number, number)
	local at, half = cframe(hand.cframe), Vector3.new(table.unpack(hand.size)) / 2
	local long = math.min(HAND[view], hand.size[3]) / 2
	local gap, middle = math.huge, math.huge
	for _, point in points do
		local p = at:PointToObjectSpace(point)
		local x, y = math.abs(p.X), math.abs(p.Y)
		local z = math.max(0, math.abs(p.Z + half.Z - long) - long)
		gap = math.min(gap, Vector3.new(math.max(0, x - half.X), math.max(0, y - half.Y), z).Magnitude)
		middle = math.min(middle, Vector3.new(x, y, z).Magnitude / half.X)
	end
	return gap, middle
end

local function check(frames: { any }, pointsOf: (frame: any, side: string, on: string?) -> { any }?)
	local problems, count = {}, 0
	for _, frame in frames do
		for _, hand in frame.hands do
			local points = pointsOf(frame, hand.side, hand.on)
			if points then
				local world = {}
				for _, point in points do
					table.insert(world, cframe(frame.item) * point)
				end
				count += 1
				local gap, middle = measure(world, hand, frame.view)
				local gun = Guns.get(frame.id)
				local beside = gun
					and gun.hold == "pistol"
					and frame.view == "first person"
					and hand.side == "left"
				if gap > GAP or middle > (if beside then BESIDE else MIDDLE[frame.view]) then
					table.insert(
						problems,
						string.format(
							"%s, %s, %s: the %s hand is %.2f away, %.2f off its middle",
							frame.id,
							frame.view,
							frame.name,
							hand.side,
							gap,
							middle
						)
					)
				end
			end
		end
	end
	assert(count > 0, "nothing was checked")
	if #problems > 0 then
		error(table.concat(problems, "\n"), 0)
	end
end

-- Kits of the usual shapes: a pouch, a flat case and a big bag.
local SHAPES = { { 0.48, 0.35, 0.18 }, { 1, 0.05, 0.6 }, { 1.2, 0.8, 0.7 } }

local function only(kind: string, shape: any?): { any }
	local shapes = {}
	if shape then
		for _, def in Items.list do
			shapes[def.id] = shape
		end
	end
	local list = {}
	for _, frame in moments(shapes) do
		if frame.kind == kind then
			table.insert(list, frame)
		end
	end
	return list
end

return {
	["both hands touch every gun in every pose"] = function()
		check(only("gun"), function(frame, side, on)
			local gun = assert(Guns.get(frame.id))
			return held(if frame.view == "soldier" then Size.gun(gun) else (Size.own(gun)), frame, side, on)
		end)
	end,
	["the hands hold a grenade, and the other one takes its ring"] = function()
		check(only("grenade"), function(frame, side)
			local middle = assert(Grenades.get(frame.id)).middle
			if side == "left" then
				-- The ring hangs in front of the fuse, just over the body.
				return if frame.name == "pull 0.55" then { Vector3.new(-0.05, middle * 2, -0.08) } else nil
			end
			local half = Vector3.new(0.08, middle, 0.08)
			return box(Vector3.new(0, middle, 0) - half, Vector3.new(0, middle, 0) + half)
		end)
	end,
	["the hands hold every blade and tool"] = function()
		check(only("melee"), function(frame)
			local points = assert(Melee.get(frame.id)).points
			local half = Vector3.new(0.035, 0.035, 0) -- the thinnest handle
			return box(points.front - half, points.grip + half)
		end)
	end,
	["one holds a kit by its near left edge, a soldier from below"] = function()
		for _, size in SHAPES do
			check(only("item", { size = size, pieces = {} }), function(frame, side)
				if side == "right" or string.sub(frame.name, 1, 4) ~= "kit " then
					return nil
				end
				if frame.view == "soldier" then -- it stands on his hand
					return line(Vector3.new(-size[1] / 2, 0, 0), Vector3.new(size[1] / 2, 0, 0))
				end
				-- It faces the eyes, so its right side is on the left.
				local x, z = size[1] / 2, -size[3] / 2
				return line(Vector3.new(x, 0, z), Vector3.new(x, size[2], z))
			end)
		end
	end,
}
