--!strict
-- What an enemy carries: its gun and magazines, gear and belongings (Pockets).
-- Drifters get their gear from every item in the game, by price: new items show up on them by
-- themselves, better ones in more dangerous places. Bosses and their men wear
-- what their Kind says.
local Builds = require("./Builds")
local Grenades = require("../Grenades")
local GunLoad = require("../Inventory/GunLoad")
local Gunsmith = require("../Gunsmith")
local HeadLight = require("../Wear/HeadLight")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Kinds = require("./Kinds")
local Lamps = require("../Guns/Lamps")
local LootRoll = require("../Inventory/LootRoll")
local Pockets = require("./Pockets")
local Rules = require("../Wear/Rules")
local Worn = require("../Wear/Worn")

-- In which someone gets dressed.
local ORDER: { Items.Slot } =
	{ "helmet", "headset", "eyes", "face", "armor", "rig", "backpack", "armband", "melee" }

type Worth = { uid: string, price: number }

local Kit = {}

Kit.BANDAGE = "bandage"

-- How often each thing is worn, for a drifter at the quiet edge and in the middle.
local WORN: { { slot: Items.Slot, low: number, high: number } } = {
	{ slot = "rig", low = 0.75, high = 1 },
	{ slot = "backpack", low = 0.35, high = 0.7 },
	{ slot = "armor", low = 0.2, high = 0.9 },
	{ slot = "helmet", low = 1, high = 1 },
	{ slot = "headset", low = 0.05, high = 0.4 },
	{ slot = "eyes", low = 0.15, high = 0.4 },
	{ slot = "face", low = 0.3, high = 0.5 },
}
local WORST, KEPT_UP = 55, 80 -- condition of guns, armor and medicine: at least, of 100
local POCKET_SHARE = 0.15 -- of what someone's gear is worth, for one thing in the pockets
-- In the dark nearly everybody with a gun has a light, on it or on the head.
local NIGHT_LIGHTS =
	{ "tac_light_pointer", "tac_light", "tac_light_compact", "tac_scout_mini", "tac_pistol_harbor_s" }
local NIGHT_HAT = "helmet_miner"
local WITHOUT = 0.1
local GUN_SHARE = 0.7 -- of what someone's gear is worth

-- The rounds this gun takes, from the cheapest (`good` 0) to the best (1).
local function roundFor(caliber: string, good: number): Items.Def?
	local rounds: { Items.Def } = {}
	for _, ammo in Items.list do
		if ammo.ammo and ammo.ammo.caliber == caliber then
			table.insert(rounds, ammo)
		end
	end
	table.sort(rounds, function(a: Items.Def, b: Items.Def): boolean
		return if a.price == b.price then a.id < b.id else a.price < b.price
	end)
	return rounds[1 + math.floor(good * (#rounds - 1) + 0.5)]
end

local function magazineFor(gun: string, good: number, own: string?): (Items.Def?, Items.Def?)
	local def = if own then Items.get(own) else LootRoll.magazineFor(gun)
	local ammo = if def and def.magazine then roundFor(def.magazine.caliber, good) else nil
	if ammo then
		return def, ammo
	end
	return nil, nil
end

-- The rounds for the gun somebody of this kind holds.
local function roundOf(gun: Items.Item?, kind: Kinds.Kind): Items.Def?
	local def = gun and Items.get(gun.id)
	if gun == nil or def == nil then
		return nil
	elseif def.holds then
		return roundFor(def.holds.caliber, kind.ammo)
	end
	local _, ammo = magazineFor(gun.id, kind.ammo)
	return ammo
end

local allGuns: { Items.Def } = {}
for _, def in Items.list do
	if def.gun then
		table.insert(allGuns, def)
	end
end

local function pickGun(kind: Kinds.Kind, look: Kinds.Look?, price: number, random: () -> number): string?
	if look and look.guns then
		local own: { Items.Def } = {}
		for _, id in look.guns do
			table.insert(own, (assert(Items.get(id), id)))
		end
		local def = Pockets.byPrice(own, price * GUN_SHARE, random)
		return if def then def.id else nil
	end
	local guns = kind.guns
	if guns then
		return guns[math.floor(random() * #guns) + 1]
	end
	local def = Pockets.byPrice(allGuns, price * GUN_SHARE, random)
	return if def then def.id else nil
end

-- Who is told what to wear also looks after it.
local function condition(kind: Kinds.Kind): number
	local look = kind.looks and kind.looks[1]
	return if kind.wears or (look and look.chance >= 1) then KEPT_UP else WORST
end

-- Loads the gun and puts it, with spare rounds, on the person. Bosses keep
-- their guns in order.
local function arm(
	person: Items.Item,
	kind: Kinds.Kind,
	gunId: string,
	danger: number,
	random: () -> number,
	newUid: Inventory.NewUid
): (Items.Item, () -> Items.Item?)
	local gun = Inventory.new(gunId, newUid())
	local gunDef = assert(Items.get(gunId), gunId)
	local magDef, ammoDef = magazineFor(gunId, kind.ammo, kind.magazine)
	local size = if magDef and magDef.magazine then magDef.magazine.size else 0
	local ammo = if ammoDef then ammoDef.id else ""
	local function magazine(share: number): Items.Item?
		if magDef == nil or size == 0 or ammoDef == nil then
			return nil
		end
		local mag = Inventory.new(magDef.id, newUid())
		mag.rounds = table.create(math.ceil(size * share), ammo)
		return mag
	end
	local shell = if gunDef.holds then roundFor(gunDef.holds.caliber, kind.ammo) else nil
	local share = 0.6 + 0.4 * random()
	local first = magazine(share)
	if shell then
		GunLoad.fill(gun, shell.id, share)
	elseif first then
		gun.parts = { magazine = first }
	end
	Gunsmith.factory(gun, newUid)
	local builds = kind.builds
	if builds then
		local place = math.clamp(danger + (random() - 0.5) * 0.5, 0, 0.999)
		Builds.fit(gun, builds[math.floor(place * #builds) + 1], random, newUid)
	end
	if kind.lights and #Lamps.of(gun, assert(Gunsmith.gun(gun))) == 0 then
		Builds.one(gun, kind.lights, newUid)
	end
	local worst = condition(kind)
	gun.durability = worst + math.floor((100 - worst) * random())
	local parts = person.parts :: { [string]: Items.Item }
	parts[gunDef.slots[1]] = gun
	return gun,
		function(): Items.Item?
			local spare = if shell then Inventory.new(shell.id, newUid()) else magazine(1)
			if shell and spare then
				spare.count = math.ceil(shell.stack / 2)
			end
			return spare
		end
end

-- What this kind always wears. The order matters: what doesn't go with the
-- things before it stays off.
local function dress(
	person: Items.Item,
	wears: { [Items.Slot]: { string } },
	random: () -> number,
	newUid: Inventory.NewUid
)
	for _, slot in ORDER do
		local choices = wears[slot]
		local id = if choices then choices[math.floor(random() * #choices) + 1] else "none"
		if id ~= "none" and Rules.clash(Worn.list(person), id) == nil then
			Inventory.put(
				person,
				Inventory.new(id, newUid()),
				{ holder = person.uid, slot = slot } :: Inventory.Target
			)
		end
	end
end

local function light(kind: Kinds.Kind, person: Items.Item, gun: Items.Item, newUid: Inventory.NewUid)
	local function lit(): boolean
		return #Lamps.of(gun, assert(Gunsmith.gun(gun))) > 0
	end
	if lit() or HeadLight.of(Worn.list(person)) then
		return
	end
	Builds.one(gun, NIGHT_LIGHTS, newUid)
	-- Only drifters pick up a miner's hat. A boss in one is a joke, and a marksman
	-- at a window stays dark.
	if lit() or kind.id ~= "drifter" then
		return
	end
	local parts = person.parts :: { [string]: Items.Item }
	local own = parts.helmet
	parts.helmet = nil
	if Rules.clash(Worn.list(person), NIGHT_HAT) == nil then
		parts.helmet = Inventory.new(NIGHT_HAT, newUid())
	else
		parts.helmet = own
	end
end

-- People who go about together are all of one sort (`sort` is their roll), so that
-- one helmet says how the whole group will fight.
local function pickLook(kind: Kinds.Kind, random: () -> number, sort: number?): Kinds.Look?
	local looks = kind.looks
	if looks == nil then
		return nil
	end
	local own = random()
	local roll = if sort and looks[1].character then sort else own
	for _, look in looks do
		roll -= look.chance
		if roll < 0 then
			return look
		end
	end
	return nil
end

local function pickStyle(styles: { Kinds.Style }, danger: number, random: () -> number): Kinds.Style
	local function weight(style: Kinds.Style): number
		return style.chance[1] + (style.chance[2] - style.chance[1]) * danger
	end
	local total = 0
	for _, style in styles do
		total += weight(style)
	end
	local roll = random() * total
	for _, style in styles do
		roll -= weight(style)
		if roll < 0 then
			return style
		end
	end
	return styles[1]
end

-- Returns the person, the gun item they hold (nil for someone with a blade),
-- their clothes, and their face if they have one of their own. `night`: they go out in the dark.
function Kit.make(
	kind: Kinds.Kind,
	danger: number,
	random: () -> number,
	newUid: Inventory.NewUid,
	night: boolean?,
	sort: number?
): (Items.Item, Items.Item?, string, string?)
	local price = kind.price[1] + (kind.price[2] - kind.price[1]) * danger
	local person = Inventory.new("@person", newUid())
	local parts: { [string]: Items.Item } = {}
	person.parts = parts

	local look = pickLook(kind, random, sort)
	local gunId = pickGun(kind, look, price, random)
	local gun: Items.Item?, spare: (() -> Items.Item?)? = nil, nil
	if gunId then
		gun, spare = arm(person, kind, gunId, danger, random, newUid)
	end
	local style = if look == nil and kind.styles then pickStyle(kind.styles, danger, random) else nil
	local clothes = if look then { look.uniform } else style and style.uniforms or kind.uniforms
	if look and look.others then
		clothes = table.move(look.others, 1, #look.others, 2, table.clone(clothes))
	end
	local wears = if look then look.wears else kind.wears
	if wears then
		dress(person, wears, random, newUid)
	end
	local picked: typeof(WORN) = if kind.wears or (look and look.chance >= 1) then {} else WORN
	for _, worn in picked do
		if look and look.wears[worn.slot] then
			continue
		end
		if random() < worn.low + (worn.high - worn.low) * danger then
			local choices: { Items.Def } = {}
			local on = Worn.list(person)
			for _, def in Items.list do
				local suits = style == nil or table.find(style.wears[worn.slot] or {}, def.id) ~= nil
				if
					suits
					and table.find(def.slots, worn.slot)
					and not def.trophy
					and Rules.clash(on, def.id) == nil
				then
					table.insert(choices, def)
				end
			end
			local def = Pockets.byPrice(choices, price, random)
			if def then
				-- Some things don't go together; then it goes without.
				Inventory.put(person, Inventory.new(def.id, newUid()), {
					holder = person.uid,
					slot = worn.slot,
				})
			end
		end
	end
	if night and gun and not kind.eyes.owl and random() >= WITHOUT then
		light(kind, person, gun, newUid)
	end
	for _ = 1, if spare then kind.spares or 2 + math.floor(random() * 2) else 0 do
		local more = (spare :: () -> Items.Item?)()
		if more then
			Inventory.stow(person, more)
		end
	end
	-- Small things last, or they sit where a magazine belongs.
	for _, belonging in kind.carries or {} do
		if random() < (belonging.chance or 1) then
			local item = Inventory.new(belonging.id, newUid())
			item.count = belonging.count
			Inventory.stow(person, item)
		end
	end
	-- What it patches itself up with is there to be found, unless it was needed.
	for _ = 1, kind.heals do
		Inventory.stow(person, Inventory.new(Kit.BANDAGE, newUid()))
	end
	local thrown: { Items.Def } = {}
	for _, def in Items.list do
		if def.grenade then
			local grenade = Grenades.get(def.grenade)
			if kind.throws == nil or (grenade and grenade.kind == kind.throws) then
				table.insert(thrown, def)
			end
		end
	end
	local many = kind.grenades[1] + (kind.grenades[2] - kind.grenades[1]) * danger
	for _ = 1, math.floor(many + random()) do
		local def = Pockets.byPrice(thrown, math.max(price * 0.3, 10000), random)
		if def then
			Inventory.stow(person, Inventory.new(def.id, newUid()))
		end
	end
	local worst, pockets = condition(kind) / 100, kind.pockets
	for _, worn in parts do
		pockets = Kinds.dressed[worn.id] or pockets
	end
	Pockets.fill(person, pockets, price * POCKET_SHARE, roundOf(gun, kind), worst, random, newUid)
	-- Nobody's armor is new.
	Inventory.walk(person, function(item)
		local def = Items.get(item.id)
		if def and def.armor then
			item.durability = math.ceil(def.armor.durability * (worst + (1 - worst) * random()))
		end
		return false
	end)
	Inventory.walk(person, function(item)
		item.found = true
		return false
	end)
	local uniform = clothes[math.floor(random() * #clothes) + 1]
	local heads = if look then look.heads else kind.heads
	local head = if heads then heads[math.floor(random() * #heads) + 1] else nil
	return person, gun, uniform, head
end

-- Fills the gun's own magazine again, for enemies with nowhere to keep spares.
function Kit.refill(gun: Items.Item, kind: Kinds.Kind)
	local def = Items.get(gun.id)
	local shell = if def and def.holds then roundFor(def.holds.caliber, kind.ammo) else nil
	if shell then
		GunLoad.fill(gun, shell.id, 1)
		return
	end
	local magDef, ammoDef = magazineFor(gun.id, kind.ammo, kind.magazine)
	local mag = GunLoad.magazine(gun)
	if mag and magDef and magDef.magazine and ammoDef then
		mag.rounds = table.create(magDef.magazine.size, ammoDef.id)
	end
end

-- Things worth taking off a dead body for this person, best first. Only what is
-- loose or worn there: nobody takes a gun apart in a hurry.
function Kit.spoils(body: Items.Item): { string }
	local found: { Worth } = {}
	local function offer(item: Items.Item)
		local def = Items.get(item.id)
		if def then
			table.insert(found, { uid = item.uid, price = def.price * Inventory.count(item) })
		end
	end
	for _, worn in body.parts or {} do
		if worn.grids == nil then
			offer(worn)
		end
		for _, grid in worn.grids or {} do
			for _, placed in grid do
				offer(placed.item)
			end
		end
	end
	for _, grid in body.grids or {} do
		for _, placed in grid do
			offer(placed.item)
		end
	end
	table.sort(found, function(a: Worth, b: Worth): boolean
		return if a.price == b.price then a.uid < b.uid else a.price > b.price
	end)
	local uids = {}
	for _, one in found do
		table.insert(uids, one.uid)
	end
	return uids
end

local SPENT = { 0.25, 0.55 } -- of a gun's condition is left
local USED = 0.5 -- how often a bandage, a grenade or a magazine is gone

-- What a long fight among themselves leaves of somebody's things. Whoever comes
-- afterwards finds a battered gun and half of the rest, not a shop.
function Kit.spent(person: Items.Item, random: () -> number)
	local gone: { string } = {}
	Inventory.walk(person, function(item)
		local def = Items.get(item.id)
		if def == nil then
			return false
		elseif def.gun then
			local left = SPENT[1] + (SPENT[2] - SPENT[1]) * random()
			item.durability = math.ceil((item.durability or 100) * left)
		elseif (def.medical or def.grenade) and random() < USED then
			table.insert(gone, item.uid)
		elseif item.rounds and def.magazine then
			local rounds = item.rounds :: { any }
			for _ = 1, math.floor(#rounds * random()) do
				table.remove(rounds)
			end
		end
		return false
	end)
	for _, uid in gone do
		Inventory.remove(person, uid)
	end
end

-- One of the bandages it still has.
function Kit.bandage(person: Items.Item): Items.Item?
	local found: Items.Item? = nil
	Inventory.walk(person, function(item)
		found = if item.id == Kit.BANDAGE then item else found
		return found ~= nil
	end)
	return found
end

-- A grenade of this sort ("frag", "flash" or "smoke") in someone's pockets.
function Kit.grenade(person: Items.Item, sort: string): Items.Item?
	local found: Items.Item? = nil
	Inventory.walk(person, function(item)
		local def = Items.get(item.id)
		local grenade = def and def.grenade and Grenades.get(def.grenade)
		if grenade and grenade.kind == sort then
			found = item
		end
		return found ~= nil
	end)
	return found
end

return Kit
