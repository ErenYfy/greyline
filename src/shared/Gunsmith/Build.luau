--!strict
-- What a gun becomes with the parts that are on it: its numbers, and where every
-- piece of it sits. The numbers in Guns are for the gun as it leaves the
-- factory, so only what differs from that counts.
local Fit = require("./Fit")
local Guns = require("../Guns")
local ItemTypes = require("../Items/Types")
local Muzzle = require("../Effects/Muzzle")
local Numbers = require("./Numbers")
local Types = require("./Types")

type Item = ItemTypes.Item

export type Totals = {
	kg: number,
	recoil: number,
	handling: number,
	aim: number,
	speed: number,
	spread: number,
	loud: number,
	reload: number,
}

export type Layout = {
	-- The gun's own meshes: how far one moved with its part, or false when it's off.
	own: { [string]: CFrame | false },
	parts: { Fitted }, -- models of their own
}

export type Fitted = {
	id: string,
	uid: string,
	path: string, -- where on the gun, "handguard/left"
	kind: string,
	frame: CFrame,
	without: { [string]: boolean }, -- meshes of the model that are off
	stretch: number, -- how much further forward its SightFront is
}

local Build = {}

-- What a gun is like without a part it should have.
local WITHOUT: { [string]: { [string]: number } } = {
	stock = { recoil = 0.35, handling = 6, aim = 0.12 },
	pistolgrip = { handling = -25, recoil = 0.1 },
}
local SHOULDER_KG = 0.03 -- less recoil for every extra kilo
local SLOW_KG = 0.04 -- slower to the eye for every extra kilo
local TUBE = "tube_rifle_std" -- a model without an item, for guns that have no tube
local HANDLING = 150 -- this many points would halve the time twice over
local GRIP_DROP = 0.12 -- studs the hand sits lower on an upright grip

local function add(totals: Totals, from: { [string]: number }, times: number)
	for key in totals :: any do
		(totals :: any)[key] += (from[key] or 0) * times
	end
end

local function sum(spots: { Fit.Spot }, factory: { [string]: string }): Totals
	local totals: Totals =
		{ kg = 0, recoil = 0, handling = 0, aim = 0, speed = 0, spread = 0, loud = 0, reload = 0 }
	for _, spot in spots do
		if spot.item then
			add(totals, Numbers[spot.item.id] :: any or {}, 1)
		elseif factory[spot.path] and not spot.closed then
			add(totals, WITHOUT[spot.slot.name] or {}, 1)
		end
	end
	return totals
end

local function factoryGun(id: string): Item
	local gun: Item = { uid = "factory", id = id }
	local count = 0
	Fit.factory(gun, function()
		count += 1
		return `factory{count}`
	end)
	return gun
end

local factorySpots: { [string]: { Fit.Spot } } = {}

local function asBuilt(id: string): { Fit.Spot }
	local known = factorySpots[id]
	if known == nil then
		known = Fit.spots(factoryGun(id))
		factorySpots[id] = known
	end
	return known
end

-- How the parts change this gun, compared to the factory's.
function Build.change(gun: Item): Totals
	local data = Fit.data(gun.id)
	local factory = if data then data.factory else {}
	local totals = sum(Fit.spots(gun), factory)
	add(totals, sum(asBuilt(gun.id), factory) :: any, -1)
	return totals
end

local function factor(change: number, least: number): number
	return math.max(least, 1 + change)
end

-- Where the bullet comes out, with this barrel and whatever is screwed on it.
local function muzzleAt(spots: { Fit.Spot }, base: Guns.Rig, data: Types.GunSlots): Vector3
	local at = base.points.Muzzle
	local own = base.points.Mount_muzzle or at
	for _, spot in spots do
		if spot.closed then
			continue
		end
		local part = spot.part
		local point = part and part.points and part.points.Muzzle
		if spot.slot.name == "barrel" and point then
			at = spot.frame * point
		elseif spot.slot.name == "muzzle" then
			local bare = part == nil
				and data.factory[spot.path] == nil
				and (spot.holder.id == spots[1].holder.id or data.art[spot.holder.id] ~= nil)
			if bare or (part and (data.art[part.id] or point == nil)) then
				-- What the gun's own model has there.
				at = spot.frame.Position + (base.points.Muzzle - own)
			elseif point then
				at = spot.frame * point
			else
				at = spot.frame.Position
			end
		end
	end
	return at
end

-- The top sight is the one to look through, not the small one next to it.
local function main(spot: Fit.Spot): boolean
	return string.find(spot.path, "offset", 1, true) == nil and string.find(spot.path, "/dot", 1, true) == nil
end

-- The gun to shoot with. Nil when a part it can't do without is missing.
function Build.gun(item: Item): Guns.Gun?
	local base = Guns.get(item.id)
	local data = Fit.data(item.id)
	if base == nil or data == nil or #Fit.missing(item) > 0 then
		return nil
	end
	local spots = Fit.spots(item)
	local c = Build.change(item)
	local points = table.clone(base.rig.points)
	points.Muzzle = muzzleAt(spots, base.rig, data)
	local zoom, sighted = 1, false
	local sight: string?, magnified, clip: string? = nil, false, nil
	local caliber = base.caliber
	local device: Guns.Device? = nil
	for _, spot in spots do
		local part = spot.part
		if part == nil then
			continue
		end
		local has: { [string]: Vector3? } = (part.points or {}) :: any
		local rear, front = has.EyeRear or has.RearAperture, has.EyeFront or has.FrontPost
		if part.kind == "optic" and main(spot) and not sighted and rear and front then
			sighted = true
			sight = part.id
			zoom *= Fit.zoom(part.id)
			points.RearAperture, points.FrontPost = spot.frame * rear, spot.frame * front
		elseif part.kind == "magnifier" then
			zoom *= Fit.zoom(part.id)
			magnified = true
		elseif part.kind == "clipon" then
			clip = part.id
		elseif part.kind == "irons" and not sighted and rear and front and math.abs(rear.X) < 0.02 then
			points.RearAperture = spot.frame * rear
			points.FrontPost = spot.frame * (front - Vector3.new(0, 0, spot.stretch))
		elseif part.kind == "foregrip" then
			local upright = string.find(part.id, "vert", 1, true) or string.find(part.id, "pod", 1, true)
			local hand = points.Handguard
			points.Handguard =
				Vector3.new(hand.X, hand.Y - (if upright then GRIP_DROP else 0), spot.frame.Position.Z)
		elseif part.kind == "barrel" and part.caliber then
			caliber = part.caliber
		elseif part.kind == "muzzle" and not spot.closed then
			device = Muzzle.device(part.id) or device -- an adapter leaves it to what is on it
		end
	end
	local gun = table.clone(base)
	gun.rig = table.clone(base.rig)
	gun.rig.points = points
	gun.rig.min = Vector3.new(base.rig.min.X, base.rig.min.Y, points.Muzzle.Z)
	gun.caliber = caliber
	gun.device = device
	gun.muzzleSpeed = base.muzzleSpeed * factor(c.speed, 0.5)
	gun.spread = base.spread * factor(c.spread, 0.3)
	gun.loud = math.max(0.15, (base.loud or 1) * factor(c.loud, 0.15))
	gun.aimZoom = base.aimZoom / zoom
	gun.optic = sighted
	gun.sight, gun.magnified, gun.clip = sight, magnified, clip
	gun.aimTime = base.aimTime
		* factor(c.aim, 0.5)
		* math.clamp(1 - c.handling / HANDLING, 0.6, 1.8)
		* factor(c.kg * SLOW_KG, 0.7)
	local push = factor(c.recoil, 0.35) * factor(-c.kg * SHOULDER_KG, 0.7)
	local recoil = table.clone(base.recoil)
	recoil.climb *= push
	recoil.side *= push
	recoil.kick *= push
	recoil.tilt *= push
	gun.recoil = recoil
	local reloadTime = table.clone(base.reloadTime)
	for kind, seconds in reloadTime do
		reloadTime[kind] = seconds * factor(c.reload, 0.6)
	end
	gun.reloadTime = reloadTime
	return gun
end

-- Where every piece sits, in the gun's own space.
function Build.layout(gun: Item): Layout
	local layout: Layout = { own = {}, parts = {} }
	local data = Fit.data(gun.id)
	if data == nil then
		return layout
	end
	local before: { [string]: CFrame } = {}
	for _, spot in asBuilt(gun.id) do
		if spot.item then
			before[spot.item.id] = spot.frame
		end
	end
	for _, meshes in data.art do
		for _, mesh in meshes do
			layout.own[mesh] = false
		end
	end
	local scoped = false
	local hidden: { string } = {}
	local fitted: { [string]: Fitted } = {} -- by the item's uid
	for _, spot in Fit.spots(gun) do
		local meshes = data.art[if spot.part then spot.part.id else spot.slot.name]
		if spot.closed then
			continue
		end
		local part = spot.part
		if part == nil then
			-- Nothing in it: a gun with no part listed for this place has its own.
			for _, mesh in meshes or {} do
				layout.own[mesh] = CFrame.new()
			end
			continue
		end
		if part.kind == "optic" and main(spot) or part.kind == "magnifier" then
			scoped = true
		end
		for _, mesh in part.hide or {} do
			table.insert(hidden, mesh)
		end
		local host = fitted[spot.holder.uid]
		for _, mesh in spot.slot.instead or {} do
			if host then
				host.without[mesh] = true
			else
				table.insert(hidden, mesh)
			end
		end
		if part.kind == "sling" or part.kind == "switch" then
			continue -- a strap and a cable: they'd have to bend to fit each gun
		end
		if meshes and before[part.id] then
			for _, mesh in meshes do
				layout.own[mesh] = spot.frame * before[part.id]:Inverse()
			end
		elseif part.made then
			local uid = (spot.item :: Item).uid
			local one: Fitted = {
				id = part.id,
				uid = uid,
				path = spot.path,
				kind = part.kind,
				frame = spot.frame,
				without = {},
				stretch = spot.stretch,
			}
			for _, mesh in spot.slot.without or {} do
				one.without[mesh] = true
			end
			fitted[uid] = one
			table.insert(layout.parts, one)
			if data.tube and part.kind == "stock" and table.find(part.codes, "LONGTUBE") == nil then
				local tube: Fitted = {
					id = TUBE,
					uid = `{uid}+tube`,
					path = spot.path,
					kind = "tube",
					frame = spot.frame,
					without = {},
					stretch = 0,
				}
				table.insert(layout.parts, tube)
			end
		end
	end
	-- The gun's own sights fold away under another one.
	if scoped then
		for name, meshes in data.art do
			if name == "irons" or string.sub(name, 1, 6) == "irons_" then
				for _, mesh in meshes do
					layout.own[mesh] = false
				end
			end
		end
	end
	for _, mesh in hidden do
		layout.own[mesh] = false
	end
	return layout
end

return Build
