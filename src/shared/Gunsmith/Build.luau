--!strict
-- What a gun becomes with the parts that are on it: its numbers, and where every
-- piece of it sits. The numbers in Guns are for the gun as it leaves the
-- factory, so only what differs from that counts.
local Fit = require("./Fit")
local Guns = require("../Guns")
local Hinges = require("./Hinges")
local ItemTypes = require("../Items/Types")
local Muzzle = require("../Effects/Muzzle")
local Numbers = require("./Numbers")
local Shapes = require("./Shapes")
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
local SHOULDERED = 0.5 -- studs from the grip to the butt; anything shorter isn't in the shoulder
local ASIDE = 0.5 -- how far something has to point down or left to be where the hand goes

-- How a part changes the way a shot feels, on top of how much it kicks: the push
-- back, to the side and the jump of the muzzle. The numbers on the page stay.
type Feel = { kick: number, side: number, tilt: number }
local FEELS: { [string]: Feel } = {
	brake = { kick = 0.75, side = 1.05, tilt = 0.95 }, -- pulls the gun forward
	comp = { kick = 1, side = 0.9, tilt = 0.7 }, -- blows it down
	silencer = { kick = 0.9, side = 0.9, tilt = 0.8 }, -- weight at the end and a softer shove
	post = { kick = 1, side = 0.75, tilt = 0.95 }, -- a fist steers best
	wedge = { kick = 1, side = 0.95, tilt = 0.85 }, -- a palm under it holds it down
}
local LEVEL: Feel = { kick = 1, side = 1, tilt = 1 }

local WEDGES = { "angle", "rake", "fin", "stop" }

local function upright(id: string): boolean
	for _, word in WEDGES do
		if string.find(id, word, 1, true) then
			return false
		end
	end
	return true
end

local function feel(spots: { Fit.Spot }): Feel
	local all = table.clone(LEVEL)
	for _, spot in spots do
		local part = spot.part
		if part == nil or spot.closed then
			continue
		end
		local one = if part.kind == "muzzle"
			then FEELS[Muzzle.device(part.id) or ""]
			elseif part.kind == "foregrip" then FEELS[if upright(part.id) then "post" else "wedge"]
			else nil
		if one then
			all.kick *= one.kick
			all.side *= one.side
			all.tilt *= one.tilt
		end
	end
	return all
end

local function add(totals: Totals, from: { [string]: number }, times: number)
	for key in totals :: any do
		(totals :: any)[key] += (from[key] or 0) * times
	end
end

local function sum(spots: { Fit.Spot }, factory: { [string]: string }): Totals
	local totals: Totals = { kg = 0, recoil = 0, handling = 0, aim = 0, speed = 0, spread = 0, loud = 0 }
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

-- Parts of the gun itself that can have iron sights on them.
local CARRIES = { barrel = true, slide = true, gasblock = true, receiver = true, stock = true }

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
		if (spot.slot.name == "barrel" or spot.slot.name == "stock") and point then
			-- A sawn-off stock brings its own end of the barrel.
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
local main = Fit.main

-- Guns whose own irons are modelled folded flat: nobody can aim with those, so with
-- no other sight on the gun a standing pair is drawn in their place. Looks and the
-- line of sight only, it isn't an item and changes no number.
local FOLDED: { [string]: true } = {
	b300_crest = true,
	b338_ridge = true,
	bg50_colossus = true,
	dg556_falke = true,
	hn300_sable = true,
	kx556_vigil = true,
	ov50_menhir = true,
	ov762_verdict = true,
}
local STANDING = "irons_fold_poly"
local BEHIND = "irons_fix_rear" -- instead of it where a front sight is fitted, as high as that
-- Irons that go on any rail and have a small hole to look through, not a notch.
local RING: { [string]: true } = { irons_fix_rear = true, irons_fold_poly = true, irons_lancer = true }

-- A fitted front sight that stands where the gun had its own, but higher: the gun's
-- own rear sight is too low for it, and there is no other front sight to use.
local function instead(gun: Item, spot: Fit.Spot, part: Types.Part): boolean
	local base = Guns.get(gun.id)
	local post: Vector3? = part.points and part.points.FrontPost
	if base == nil or post == nil then
		return false
	end
	local off = spot.frame * post - base.rig.points.FrontPost
	return math.abs(off.Z) < 0.1 and math.abs(off.Y) > 0.03
end

local function raised(gun: Item): Item
	if gun.parts and gun.parts.irons then
		return gun
	end
	local standing: string? = if FOLDED[gun.id] then STANDING else nil
	for _, spot in Fit.spots(gun) do
		local part = spot.part
		if part == nil or spot.closed then
			continue
		elseif part.kind == "optic" and main(spot) then
			return gun
		elseif part.kind == "frontsight" and (standing or instead(gun, spot, part)) then
			standing = BEHIND
		end
	end
	if standing == nil then
		return gun
	end
	local up = table.clone(gun)
	up.parts = table.clone(gun.parts or {})
	local own: any = up.parts
	own.irons = { uid = `{gun.uid}+irons`, id = standing :: string }
	return up
end

-- The gun to shoot with. Nil when a part it can't do without is missing.
function Build.gun(item: Item): Guns.Gun?
	local base = Guns.get(item.id)
	local data = Fit.data(item.id)
	if base == nil or data == nil or #Fit.missing(item) > 0 then
		return nil
	end
	local spots = Fit.spots(raised(item))
	local c = Build.change(item)
	local points, pivots = table.clone(base.rig.points), base.rig.pivots
	local legs: string? = nil
	points.Muzzle = muzzleAt(spots, base.rig, data)
	local grips, max = table.clone(base.rig.grips), base.rig.max
	local busy: { { number } } = {}
	local zoom, sighted, ironed = 1, false, false
	local ring: true? = nil
	local magnifies: Guns.Magnifies? = nil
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
			magnifies = Fit.magnifies(part.id)
			points.RearAperture, points.FrontPost = spot.frame * rear, spot.frame * front
		elseif part.kind == "irons" and not sighted and (rear or front) and not (rear and front) then
			-- Half a pair: the other half is the gun's own, or a part of its own.
			if rear then
				ironed = true
				ring = RING[part.id]
				-- The sight the gun came with is part of its model: that one knows where its hole is.
				points.RearAperture = if data.art[part.id]
					then base.rig.points.RearAperture
					else spot.frame * rear
			else
				points.FrontPost = spot.frame * (front :: Vector3)
			end
		elseif part.kind == "frontsight" and ironed and not sighted and front then
			points.FrontPost = spot.frame * front
		elseif CARRIES[part.kind] and not sighted and not spot.closed and not ironed then
			-- Brings its own front sight, or the rear one too.
			if has.RearAperture then
				points.RearAperture = spot.frame * has.RearAperture
			end
			if has.FrontPost then
				points.FrontPost = spot.frame * has.FrontPost
			end
		elseif part.kind == "magnifier" then
			zoom *= Fit.zoom(part.id)
			magnified = true
		elseif part.kind == "clipon" then
			clip = part.id
		elseif part.kind == "irons" and not sighted and rear and front and math.abs(rear.X) < 0.02 then
			ironed = true
			ring = RING[part.id]
			points.RearAperture = spot.frame * rear
			points.FrontPost = spot.frame * (front - Vector3.new(0, 0, spot.stretch))
		elseif part.kind == "foregrip" then
			local hold = Shapes.holds[part.id]
			points.Handguard = Vector3.new(points.Handguard.X, points.Handguard.Y, spot.frame.Position.Z)
			if hold and not spot.closed then
				grips.hold = if data.art[part.id] then hold else spot.frame * hold
			end
		elseif part.kind == "magazine" then
			local foot = Shapes.feet[part.id]
			if foot and grips.magazine and data.art[part.id] == nil then
				grips.magazine = spot.frame * foot
			end
		elseif part.kind == "stock" then
			local butt = Shapes.butts[part.id]
			if butt and not spot.closed and data.art[part.id] == nil then
				local back = (spot.frame * Vector3.new(0, 0, butt)).Z
				if back - points.PistolGrip.Z > SHOULDERED then
					max = Vector3.new(max.X, max.Y, back)
				end
			end
		elseif (part.kind == "tactical" or part.kind == "bipod") and not spot.closed then
			local ends = Shapes.lengths[part.id]
			-- On top it's out of the way; below and on the left the hand would be in it.
			local down = spot.frame.UpVector * (if part.hangs then -1 else 1)
			if ends and (down.Y < -ASIDE or down.X < -ASIDE) then
				table.insert(busy, { spot.frame.Position.Z + ends[1], spot.frame.Position.Z + ends[2] })
			end
			local hinge = Hinges.list[part.id]
			if hinge then
				legs = part.id
				if hinge.at then
					pivots = table.clone(pivots)
					pivots.Bipod = spot.frame * hinge.at
				end
			end
		elseif part.kind == "barrel" and part.caliber then
			caliber = part.caliber
		elseif part.kind == "muzzle" and not spot.closed then
			device = Muzzle.device(part.id) or device -- an adapter leaves it to what is on it
		end
	end
	local gun = table.clone(base)
	gun.rig = table.clone(base.rig)
	gun.rig.points, gun.rig.pivots = points, pivots
	grips.busy = if #busy > 0 then busy else nil
	gun.rig.grips, gun.rig.max = grips, max
	gun.rig.min = Vector3.new(base.rig.min.X, base.rig.min.Y, points.Muzzle.Z)
	gun.caliber, gun.legs = caliber, legs
	gun.device = device
	gun.muzzleSpeed = base.muzzleSpeed * factor(c.speed, 0.5)
	gun.spread = base.spread * factor(c.spread, 0.3)
	gun.loud = math.max(0.15, (base.loud or 1) * factor(c.loud, 0.15))
	gun.aimZoom = base.aimZoom / zoom
	gun.magnifies = magnifies
	gun.weight = math.max(0.3, base.weight + c.kg)
	gun.optic = sighted
	gun.ring = ring
	gun.sight, gun.magnified, gun.clip = sight, magnified, clip
	gun.aimTime = base.aimTime
		* factor(c.aim, 0.5)
		* math.clamp(1 - c.handling / HANDLING, 0.6, 1.8)
		* factor(c.kg * SLOW_KG, 0.7)
	local push = factor(c.recoil, 0.35) * factor(-c.kg * SHOULDER_KG, 0.7)
	local recoil = table.clone(base.recoil)
	-- Its own parts are in the gun's numbers already.
	local new, old = feel(spots), feel(asBuilt(item.id))
	recoil.climb *= push
	recoil.side *= push * new.side / old.side
	recoil.kick *= push * new.kick / old.kick
	recoil.tilt *= push * new.tilt / old.tilt
	gun.recoil = recoil
	return gun
end

-- Where every piece sits, in the gun's own space.
function Build.layout(item: Item): Layout
	local gun = raised(item)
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
	local fronted = false -- has a front sight that was bought
	for _, spot in Fit.spots(gun) do
		scoped = scoped or (spot.part ~= nil and spot.part.kind == "optic" and not spot.closed and main(spot))
		fronted = fronted or (spot.part ~= nil and spot.part.kind == "frontsight")
	end
	local hidden: { string } = {}
	local moved: { [string]: Vector3 } = {}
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
		for mesh, by in part.moves or {} do
			moved[mesh] = by
		end
		local host = fitted[spot.holder.uid]
		for _, mesh in spot.slot.instead or {} do
			if host then
				host.without[mesh] = true
			else
				table.insert(hidden, mesh)
			end
		end
		if part.folds and scoped then
			continue -- flat, out of the scope's picture
		end
		if part.kind == "sling" or part.kind == "switch" then
			continue -- a strap and a cable: they'd have to bend to fit each gun
		end
		for _, mesh in if fronted and part.kind == "irons" then {} else part.keeps or {} do
			layout.own[mesh] = CFrame.new()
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
	for mesh, by in moved do
		layout.own[mesh] = CFrame.new(by)
	end
	return layout
end

return Build
