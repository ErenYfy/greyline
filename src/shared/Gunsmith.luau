--!strict
-- Gunsmith maths. Pure module (runs under Lune): the stats sheet of a weapon
-- build and its A > B comparison against another build, the damage-vs-distance
-- curves per armor class, axis ticks, the part options for one slot, cart
-- previews and totals, and the camera projection used to place the slot
-- markers on the 3D gun. The client draws all of it (src/client/ModPanel.luau);
-- the server never trusts any of it (ModOps and Trading decide).
--
-- Damage curves come from the real rules: Ballistics.resolve at full armor
-- durability gives the expected damage of one round (penetration chance times
-- the penetrating damage plus the blunt share), times the pellet count. The
-- game has no damage falloff with distance: a round keeps its damage until the
-- server's range cutoff (Weapons `range`) or until drag stops it, so each curve
-- is flat and drops to zero at the effective range.

local Ammo = require("./Ammo")
local Items = require("./Items")
local Types = require("./Types")
local WeaponMods = require("./WeaponMods")
local Weapons = require("./Weapons")

type ItemInstance = Types.ItemInstance

local Gunsmith = {}

Gunsmith.M_PER_STUD = 0.28
-- Armor classes drawn on the graph (0 = no armor).
Gunsmith.ARMOR_CLASSES = table.freeze({ 0, 2, 4, 6 })
Gunsmith.CURVE_SAMPLES = 16

-- The numbers the stats panel shows for one build.
export type Sheet = {
	ammoId: string?,
	velocity: number, -- m/s at the muzzle
	range: number, -- m, where rounds stop counting
	dispersion: number, -- mrad, aimed
	fireModes: { Types.FireMode },
	rpm: number,
	mass: number, -- kg, weapon + parts + magazine
	adsTime: number, -- s
	reload: number, -- s, magazine swap with a round chambered
	reloadEmpty: number, -- s, swap + chambering
	recoil: number, -- degrees of vertical kick
	ergonomics: number, -- 0-100
}

export type Row = {
	key: string,
	label: string,
	text: string, -- value of this build, with unit
	fraction: number?, -- 0-1 bar length (nil = no bar)
	before: string?, -- value of the build compared against, when it differs
	good: boolean?, -- the change is better (true) / worse (false); nil = no change
}

export type Point = { x: number, y: number }
export type Curve = { class: number, label: string, damage: number, points: { Point } }
export type Graph = { range: number, top: number, curves: { Curve } }

-- What the player owns: an item and the grid it sits in.
export type Owned = { item: ItemInstance, fromId: string }
-- A trader offer the player can take now (unlocked, in stock).
export type Offer = { traderId: string, id: string, price: number }

export type OptionKind = "none" | "installed" | "owned" | "trader"
export type Option = {
	kind: OptionKind,
	defId: string?,
	item: ItemInstance?, -- owned / installed
	fromId: string?, -- owned
	traderId: string?, -- trader
	price: number?, -- trader, per unit
}

export type CartEntry = { path: string, defId: string, traderId: string, price: number }

-- Ammunition --------------------------------------------------------------------

-- The round the stats are for: the chambered one, else the next in the
-- magazine, else the first known round of the caliber.
function Gunsmith.ammoOf(weapon: ItemInstance): string?
	if weapon.chambered ~= nil and Ammo.get(weapon.chambered) ~= nil then
		return weapon.chambered
	end
	local mag = weapon.mag
	local rounds = if mag then mag.rounds else nil
	if rounds ~= nil and #rounds > 0 and Ammo.get(rounds[#rounds]) ~= nil then
		return rounds[#rounds]
	end
	local stats = Weapons.get(weapon.defId)
	if stats == nil then
		return nil
	end
	local list = Ammo.forCaliber(stats.caliber)
	return if #list > 0 then list[1].id else nil
end

-- Sheet ----------------------------------------------------------------------------

-- Studs a round of this ammo counts for from this weapon: the server's range
-- cutoff, or where linear drag would stop it if that comes first.
local function rangeStuds(stats: Weapons.WeaponStats, ammo: Ammo.AmmoStats?, velocityFactor: number): number
	if ammo == nil then
		return stats.range
	end
	local drag = Ammo.dragOf(ammo)
	if drag <= 0 then
		return stats.range
	end
	return math.min(stats.range, ammo.velocity * velocityFactor / drag)
end

function Gunsmith.sheet(weapon: ItemInstance, ammoId: string?): Sheet
	local stats = Weapons.get(weapon.defId)
	assert(stats ~= nil, `unknown weapon {weapon.defId}`)
	local handling = WeaponMods.aggregate(weapon)
	local id = ammoId or Gunsmith.ammoOf(weapon)
	local ammo = if id then Ammo.get(id) else nil
	local mass = handling.weight
	local magDef = if weapon.mag then Items.get(weapon.mag.defId) else nil
	if magDef ~= nil then
		mass += magDef.weight
	end
	return {
		ammoId = if ammo then ammo.id else nil,
		velocity = if ammo then ammo.velocity * handling.velocity * Gunsmith.M_PER_STUD else 0,
		range = rangeStuds(stats, ammo, handling.velocity) * Gunsmith.M_PER_STUD,
		dispersion = math.rad(stats.adsSpread * handling.spread) * 1000,
		fireModes = table.clone(stats.fireModes),
		rpm = stats.rpm,
		mass = mass,
		adsTime = handling.adsTime,
		reload = stats.reloadTime,
		reloadEmpty = stats.reloadTime + stats.chamberTime,
		recoil = handling.recoilVertical,
		ergonomics = handling.ergonomics,
	}
end

type RowSpec = {
	key: string,
	label: string,
	unit: string,
	decimals: number,
	scale: number, -- value that fills the bar
	lowerBetter: boolean,
}

-- Numeric rows, in panel order (ammunition and fire modes are text rows).
Gunsmith.ROWS = table.freeze({
	{
		key = "velocity",
		label = "Muzzle velocity",
		unit = "m/s",
		decimals = 0,
		scale = 1000,
		lowerBetter = false,
	},
	{ key = "range", label = "Maximum range", unit = "m", decimals = 0, scale = 1000, lowerBetter = false },
	{ key = "dispersion", label = "Dispersion", unit = "mrad", decimals = 2, scale = 15, lowerBetter = true },
	{ key = "rpm", label = "Rate of fire", unit = "rpm", decimals = 0, scale = 1200, lowerBetter = false },
	{ key = "mass", label = "Mass", unit = "kg", decimals = 2, scale = 8, lowerBetter = true },
	{ key = "recoil", label = "Recoil", unit = "°", decimals = 2, scale = 4, lowerBetter = true },
	{ key = "ergonomics", label = "Ergonomics", unit = "", decimals = 0, scale = 100, lowerBetter = false },
	{ key = "adsTime", label = "ADS time", unit = "s", decimals = 2, scale = 0.6, lowerBetter = true },
	{ key = "reload", label = "Reload time", unit = "s", decimals = 2, scale = 6, lowerBetter = true },
	{
		key = "reloadEmpty",
		label = "Empty reload time",
		unit = "s",
		decimals = 2,
		scale = 6,
		lowerBetter = true,
	},
} :: { RowSpec })

local function number(n: number, decimals: number): string
	return string.format(`%.{decimals}f`, n)
end

-- (b - a, whether b is better) for one stat; good is nil when they round equal.
function Gunsmith.compare(a: number, b: number, lowerBetter: boolean, decimals: number?): (number, boolean?)
	local diff = b - a
	local step = 0.5 * 10 ^ -(decimals or 2)
	if math.abs(diff) < step then
		return 0, nil
	end
	return diff, if lowerBetter then diff < 0 else diff > 0
end

local function modesText(modes: { Types.FireMode }): string
	local words: { string } = {}
	for _, m in modes do
		table.insert(words, string.upper(m))
	end
	return table.concat(words, " | ")
end

-- The panel rows for `sheet`. With `base`, rows that differ carry the base
-- value in `before` and whether `sheet` is the better one in `good`.
-- `ammoName` turns an ammo id into words (the client passes the item name).
function Gunsmith.rows(sheet: Sheet, base: Sheet?, ammoName: ((string?) -> string)?): { Row }
	local rows: { Row } = {}
	local name = ammoName or function(id: string?): string
		return id or "-"
	end
	local ammoRow: Row = { key = "ammo", label = "Ammunition", text = name(sheet.ammoId) }
	if base ~= nil and base.ammoId ~= sheet.ammoId then
		ammoRow.before = name(base.ammoId)
	end
	table.insert(rows, ammoRow)
	local values = sheet :: any
	local baseValues = base :: any
	for _, spec in Gunsmith.ROWS do
		local value = values[spec.key] :: number
		local unit = if spec.unit == "" then "" elseif spec.unit == "°" then "°" else ` {spec.unit}`
		local row: Row = {
			key = spec.key,
			label = spec.label,
			text = number(value, spec.decimals) .. unit,
			fraction = math.clamp(value / spec.scale, 0, 1),
		}
		if baseValues ~= nil then
			local was = baseValues[spec.key] :: number
			local _, good = Gunsmith.compare(was, value, spec.lowerBetter, spec.decimals)
			if good ~= nil then
				row.before = number(was, spec.decimals)
				row.good = good
			end
		end
		table.insert(rows, row)
		if spec.key == "range" then
			-- Fire modes sit after the range block, as text.
			local modes: Row = { key = "fireModes", label = "Fire modes", text = modesText(sheet.fireModes) }
			if base ~= nil and modesText(base.fireModes) ~= modes.text then
				modes.before = modesText(base.fireModes)
			end
			table.insert(rows, modes)
		end
	end
	return rows
end

-- Damage graph ---------------------------------------------------------------

-- Expected flesh damage of one shot (all pellets) of `ammo` against armor of
-- `class` at full durability (0 = no armor). Same numbers as Ballistics.resolve
-- without the ricochet roll (that depends on the armor piece).
function Gunsmith.expectedDamage(ammo: Ammo.AmmoStats, class: number): number
	local pellets = Ammo.pelletCount(ammo)
	if class <= 0 then
		return ammo.damage * pellets
	end
	local protection = class * 10
	local chance = math.clamp(0.5 + (ammo.penetration - protection) / 20, 0.03, 0.97)
	local through = ammo.damage * (1 - 0.25 * math.clamp(protection / 60, 0, 1))
	local blunt = ammo.damage * (0.08 + 0.03 * (6 - class))
	return (chance * through + (1 - chance) * blunt) * pellets
end

-- One curve per armor class over 0..range metres, `samples` points each plus
-- the drop to zero at the range.
function Gunsmith.curves(ammoId: string?, range: number, samples: number?): Graph
	local ammo = if ammoId then Ammo.get(ammoId) else nil
	local n = math.max(2, samples or Gunsmith.CURVE_SAMPLES)
	local curves: { Curve } = {}
	local top = 0
	for _, class in Gunsmith.ARMOR_CLASSES do
		local damage = if ammo then Gunsmith.expectedDamage(ammo, class) else 0
		top = math.max(top, damage)
		local points: { Point } = {}
		for i = 0, n - 1 do
			table.insert(points, { x = range * i / (n - 1), y = damage })
		end
		table.insert(points, { x = range, y = 0 })
		table.insert(curves, {
			class = class,
			label = if class == 0 then "None" else `Class {class}`,
			damage = damage,
			points = points,
		})
	end
	return { range = range, top = top, curves = curves }
end

-- `count` + 1 evenly spaced ticks from 0 to `max` (rounded to whole numbers
-- when the step allows).
function Gunsmith.ticks(max: number, count: number): { number }
	local out: { number } = {}
	local steps = math.max(1, count)
	for i = 0, steps do
		local v = max * i / steps
		table.insert(out, if max / steps >= 5 then math.floor(v + 0.5) else v)
	end
	return out
end

-- Map a graph point to 0-1 plot coordinates (x right, y down).
function Gunsmith.plot(p: Point, range: number, top: number): (number, number)
	local x = if range > 0 then p.x / range else 0
	local y = if top > 0 then 1 - p.y / top else 1
	return math.clamp(x, 0, 1), math.clamp(y, 0, 1)
end

-- Markers ----------------------------------------------------------------------------

-- Screen position (pixels from the frame's top-left) of a point given in
-- camera space (X right, Y up, -Z forward), for a camera with vertical field
-- of view `fov` degrees drawing into a w x h frame. `visible` is false behind
-- the camera.
function Gunsmith.project(
	x: number,
	y: number,
	z: number,
	fov: number,
	w: number,
	h: number
): (number, number, boolean)
	if z >= -1e-4 or w <= 0 or h <= 0 then
		return 0, 0, false
	end
	local t = math.tan(math.rad(fov) / 2)
	local depth = -z
	local ndcX = x / (depth * t * (w / h))
	local ndcY = y / (depth * t)
	return (0.5 + ndcX / 2) * w, (0.5 - ndcY / 2) * h, true
end

-- Part options --------------------------------------------------------------------

local function nameOf(defId: string): string
	local def = Items.get(defId)
	return if def then def.name else defId
end

-- What can go in the slot at `path`: "None" first, the installed part, then
-- the player's own parts that fit (by name), then trader parts that fit and
-- the player doesn't already own (cheapest trader per part, by price). Fit is
-- judged as if the slot were empty (WeaponMods.canAttachItem / canAttach).
function Gunsmith.options(weapon: ItemInstance, path: string, owned: { Owned }, offers: { Offer }): { Option }
	local out: { Option } = { { kind = "none" :: OptionKind } }
	local without, current = WeaponMods.detach(weapon, path)
	if current ~= nil then
		table.insert(out, { kind = "installed" :: OptionKind, defId = current.defId, item = current })
	end
	local mine: { Option } = {}
	local ownedIds: { [string]: boolean } = {}
	for _, o in owned do
		local def = Items.get(o.item.defId)
		if def ~= nil and def.category == "Mod" and WeaponMods.canAttachItem(without, path, o.item) then
			ownedIds[o.item.defId] = true
			table.insert(
				mine,
				{ kind = "owned" :: OptionKind, defId = o.item.defId, item = o.item, fromId = o.fromId }
			)
		end
	end
	table.sort(mine, function(a: Option, b: Option): boolean
		local na, nb = nameOf(a.defId :: string), nameOf(b.defId :: string)
		if na ~= nb then
			return na < nb
		end
		return (a.item :: ItemInstance).uid < (b.item :: ItemInstance).uid
	end)
	local cheapest: { [string]: Offer } = {}
	for _, offer in offers do
		local def = Items.get(offer.id)
		if
			def ~= nil
			and def.category == "Mod"
			and not ownedIds[offer.id]
			and (current == nil or current.defId ~= offer.id)
			and WeaponMods.canAttach(without, path, offer.id)
		then
			local best = cheapest[offer.id]
			if best == nil or offer.price < best.price then
				cheapest[offer.id] = offer
			end
		end
	end
	local shop: { Option } = {}
	for id, offer in cheapest do
		table.insert(
			shop,
			{ kind = "trader" :: OptionKind, defId = id, traderId = offer.traderId, price = offer.price }
		)
	end
	table.sort(shop, function(a: Option, b: Option): boolean
		if a.price ~= b.price then
			return (a.price :: number) < (b.price :: number)
		end
		return (a.defId :: string) < (b.defId :: string)
	end)
	table.move(mine, 1, #mine, #out + 1, out)
	table.move(shop, 1, #shop, #out + 1, out)
	return out
end

-- Previews and cart ----------------------------------------------------------------

local function depthOf(path: string): number
	local _, n = string.gsub(path, "/", "")
	return n
end

-- Cart entries shallow paths first (parents before the parts that sit on them).
function Gunsmith.cartOrder(cart: { CartEntry }): { CartEntry }
	local list = table.clone(cart)
	table.sort(list, function(a: CartEntry, b: CartEntry): boolean
		local da, db = depthOf(a.path), depthOf(b.path)
		if da ~= db then
			return da < db
		end
		return a.path < b.path
	end)
	return list
end

-- A copy of `weapon` with the slot at `path` emptied (defId nil) or holding a
-- fresh `defId` part. Nil when the part can't go there.
function Gunsmith.preview(weapon: ItemInstance, path: string, defId: string?): ItemInstance?
	local without = WeaponMods.detach(weapon, path)
	if defId == nil then
		return without
	end
	if not WeaponMods.canAttach(without, path, defId) then
		return nil
	end
	local part: ItemInstance = { uid = `preview-{path}`, defId = defId, stack = 1, foundInRaid = false }
	return WeaponMods.attach(without, path, part)
end

-- The weapon as it will be after buying the cart, and the entries that still
-- fit (in purchase order). Entries that no longer fit are dropped.
function Gunsmith.applyCart(weapon: ItemInstance, cart: { CartEntry }): (ItemInstance, { CartEntry })
	local build = weapon
	local kept: { CartEntry } = {}
	for _, entry in Gunsmith.cartOrder(cart) do
		local after = Gunsmith.preview(build, entry.path, entry.defId)
		if after ~= nil then
			build = after
			table.insert(kept, entry)
		end
	end
	return build, kept
end

-- The cart with `entry` in it (one part per slot path: a new pick replaces the old).
function Gunsmith.addToCart(cart: { CartEntry }, entry: CartEntry): { CartEntry }
	local out: { CartEntry } = {}
	for _, e in cart do
		if e.path ~= entry.path then
			table.insert(out, e)
		end
	end
	table.insert(out, entry)
	return out
end

-- The cart without the entry at `path` and anything planned under it.
function Gunsmith.removeFromCart(cart: { CartEntry }, path: string): { CartEntry }
	local out: { CartEntry } = {}
	local prefix = path .. "/"
	for _, e in cart do
		if e.path ~= path and string.sub(e.path, 1, #prefix) ~= prefix then
			table.insert(out, e)
		end
	end
	return out
end

-- (total price, number of parts, whether `marks` covers it).
function Gunsmith.cartTotal(cart: { CartEntry }, marks: number?): (number, number, boolean)
	local total = 0
	for _, e in cart do
		total += math.max(0, e.price)
	end
	return total, #cart, marks == nil or marks >= total
end

return table.freeze(Gunsmith)
