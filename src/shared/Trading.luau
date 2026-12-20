--!strict
-- Trader rules: prices, sell offers, reputation, per-player stock limits and
-- the buy/sell operations themselves. Pure module (runs under Lune); the
-- server wraps it in remotes (src/server/TraderRemotes.luau) and the client
-- uses the same price functions to show quotes. The server's answer wins.
--
-- Reputation: each trader keeps a level (1-4, PLAN.md section 9) and the
-- Marks spent there. Spending raises the level at REP_THRESHOLDS; quests can
-- raise `level` directly later, so the level is stored, never lowered.
--
-- Stock: offers with a `stock` limit count what this player bought since the
-- last restock. Restocks happen every RESTOCK_SECONDS per player and trader.

local Grid = require("./Grid")
local Items = require("./Items")
local TraderStock = require("./TraderStock")
local Types = require("./Types")
local WeaponMods = require("./WeaponMods")

type GridState = Types.GridState
type ItemInstance = Types.ItemInstance
type ItemDef = Types.ItemDef
type TraderId = TraderStock.TraderId

export type TraderState = {
	level: number,
	spent: number, -- Marks spent at this trader, ever
	bought: { [string]: number }, -- units bought per item id since the last restock
	restockAt: number, -- os.time() of the next restock
}

-- The parts of a profile trading touches (ProfileData fits this shape).
export type Account = {
	marks: number,
	stash: GridState,
	traders: { [string]: TraderState },
}

export type OfferView = {
	id: string,
	price: number, -- per unit
	level: number,
	locked: boolean, -- above the player's level
	left: number?, -- units left this restock (nil = unlimited)
	maxCount: number, -- most units one purchase may take
}

export type TraderView = {
	id: string,
	name: string,
	blurb: string,
	level: number,
	spent: number,
	nextLevelAt: number?, -- Marks spent needed for the next level (nil at max)
	restockIn: number, -- seconds
	buys: { string }?, -- categories bought (nil = anything)
	offers: { OfferView },
}

export type View = { marks: number, traders: { TraderView } }

-- Makes a fresh item (uids come from the profile on the server).
export type MakeItem = (defId: string, stack: number) -> ItemInstance

local Trading = {}

-- Marks spent to reach each level (index = level).
Trading.REP_THRESHOLDS = table.freeze({ 0, 150_000, 500_000, 1_200_000 })
Trading.RESTOCK_SECONDS = 60 * 60
-- Most non-stackable items one purchase may take; stackables take up to 4 stacks.
Trading.MAX_UNITS = 5
Trading.MAX_STACKS = 4
-- Condition scales a sell offer between these (worn out .. like new).
Trading.WORN_FACTOR = 0.3

function Trading.isTrader(id: unknown): boolean
	return type(id) == "string" and table.find(TraderStock.IDS, id :: any) ~= nil
end

function Trading.levelForSpent(spent: number): number
	local level = 1
	for i, need in Trading.REP_THRESHOLDS do
		if spent >= need then
			level = i
		end
	end
	return level
end

-- The player's state at trader `id`, created on first use and restocked if due.
function Trading.state(account: Account, id: TraderId, now: number): TraderState
	local s = account.traders[id]
	if s == nil then
		s = { level = 1, spent = 0, bought = {}, restockAt = now + Trading.RESTOCK_SECONDS }
		account.traders[id] = s
	end
	-- Fill fields missing from older saves.
	s.level = math.clamp(math.floor(tonumber(s.level) or 1), 1, TraderStock.MAX_LEVEL)
	s.spent = math.max(0, tonumber(s.spent) or 0)
	if type(s.bought) ~= "table" then
		s.bought = {}
	end
	if type(s.restockAt) ~= "number" then
		s.restockAt = 0
	end
	if now >= s.restockAt then
		s.bought = {}
		s.restockAt = now + Trading.RESTOCK_SECONDS
	end
	return s
end

-- Most units of `def` a single purchase may take.
function Trading.maxCount(def: ItemDef): number
	if def.maxStack > 1 then
		return def.maxStack * Trading.MAX_STACKS
	end
	return Trading.MAX_UNITS
end

-- Units left this restock (nil = unlimited).
function Trading.stockLeft(state: TraderState, offer: TraderStock.Offer): number?
	if offer.stock == nil then
		return nil
	end
	return math.max(0, offer.stock - (state.bought[offer.id] or 0))
end

-- Condition of an item, 0-1 (1 = new). Weapons, armor, meds and keys wear.
function Trading.condition(item: ItemInstance): number
	local def = Items.get(item.defId)
	if def == nil then
		return 1
	end
	local fraction = 1
	if def.category == "Weapon" then
		fraction = (item.durability or 100) / 100
	elseif def.armor ~= nil then
		local max = def.armor.durability
		fraction = if max > 0 then (item.durability or max) / max else 1
	elseif def.med ~= nil then
		local max = def.med.resource
		fraction = if max > 0 then (item.resource or max) / max else 1
	elseif def.keyUses ~= nil then
		fraction = if def.keyUses > 0 then (item.usesLeft or def.keyUses) / def.keyUses else 1
	end
	return math.clamp(fraction, 0, 1)
end

-- Base value in Marks of an item and everything in or on it: installed parts,
-- the inserted magazine, loaded and chambered rounds. Condition applies to
-- the item itself, not to its parts (each part has its own).
function Trading.baseValue(item: ItemInstance): number
	local def = Items.get(item.defId)
	if def == nil then
		return 0
	end
	local own = def.basePrice * math.max(1, item.stack)
	local worn = Trading.WORN_FACTOR + (1 - Trading.WORN_FACTOR) * Trading.condition(item)
	local value = own * worn
	local mods = item.mods
	if mods ~= nil then
		for _, part in mods do
			value += Trading.baseValue(part)
		end
	end
	local mag = item.mag
	if mag ~= nil then
		value += Trading.baseValue(mag)
	end
	local rounds = item.rounds
	if rounds ~= nil then
		for _, ammoId in rounds do
			local ammo = Items.get(ammoId)
			value += if ammo then ammo.basePrice else 0
		end
	end
	local chambered = item.chambered
	if chambered ~= nil then
		local ammo = Items.get(chambered)
		value += if ammo then ammo.basePrice else 0
	end
	return value
end

-- Whether trader `id` buys items of this kind.
function Trading.buysItem(id: TraderId, def: ItemDef): boolean
	if def.category == "Money" then
		return true -- loose Marks are cashed in anywhere
	end
	local buys = TraderStock.get(id).buys
	return buys == nil or table.find(buys, def.category) ~= nil
end

-- What trader `id` pays for `item`, or nil and a reason it won't buy it.
function Trading.sellPrice(id: TraderId, item: ItemInstance): (number?, string?)
	local def = Items.get(item.defId)
	if def == nil then
		return nil, "Unknown item."
	end
	if def.basePrice <= 0 then
		return nil, "Nobody buys that."
	end
	if not Trading.buysItem(id, def) then
		return nil, `{TraderStock.get(id).name} doesn't buy that.`
	end
	local contents = item.contents
	if contents ~= nil and next(contents.entries) ~= nil then
		return nil, "Empty it first."
	end
	-- Fitted pouches (GearMods) carry their own small grids.
	for _, part in item.mods or {} do
		local pouch = part.contents
		if pouch ~= nil and next(pouch.entries) ~= nil then
			return nil, "Empty its pouches first."
		end
	end
	if def.category == "Money" then
		return def.basePrice * item.stack, nil
	end
	local trader = TraderStock.get(id)
	local factor = trader.sellFactor
	local favored = trader.favored
	if favored ~= nil and trader.favoredFactor ~= nil and table.find(favored, def.category) ~= nil then
		factor = trader.favoredFactor
	end
	return math.max(1, math.floor(Trading.baseValue(item) * factor)), nil
end

local function offerView(id: TraderId, state: TraderState, o: TraderStock.Offer): OfferView
	local def = Items.getOrError(o.id)
	return {
		id = o.id,
		price = TraderStock.price(id, o),
		level = o.level,
		locked = o.level > state.level,
		left = Trading.stockLeft(state, o),
		maxCount = Trading.maxCount(def),
	}
end

-- What the trader screen shows (restocks any trader that is due).
function Trading.view(account: Account, now: number): View
	local list: { TraderView } = {}
	for _, id in TraderStock.IDS do
		local t = TraderStock.get(id)
		local state = Trading.state(account, id, now)
		local offers: { OfferView } = {}
		for _, o in t.offers do
			table.insert(offers, offerView(id, state, o))
		end
		local nextAt = Trading.REP_THRESHOLDS[state.level + 1]
		table.insert(list, {
			id = id,
			name = t.name,
			blurb = t.blurb,
			level = state.level,
			spent = state.spent,
			nextLevelAt = nextAt,
			restockIn = math.max(0, state.restockAt - now),
			buys = if t.buys then table.clone(t.buys) :: { string } else nil,
			offers = offers,
		})
	end
	return { marks = account.marks, traders = list }
end

-- Checks a purchase without changing anything. Returns the total price.
function Trading.checkBuy(
	account: Account,
	id: TraderId,
	itemId: string,
	count: number,
	now: number
): (boolean, string?, number?)
	local offer = TraderStock.find(id, itemId)
	local def = Items.get(itemId)
	if offer == nil or def == nil then
		return false, "Not for sale here.", nil
	end
	if count < 1 or count % 1 ~= 0 or count > Trading.maxCount(def) then
		return false, "Invalid amount.", nil
	end
	local state = Trading.state(account, id, now)
	if offer.level > state.level then
		return false, `Needs {TraderStock.get(id).name} level {offer.level}.`, nil
	end
	local left = Trading.stockLeft(state, offer)
	if left ~= nil and count > left then
		return false,
			if left == 0 then "Sold out until the restock." else `Only {left} left until the restock.`,
			nil
	end
	local total = TraderStock.price(id, offer) * count
	if account.marks < total then
		return false, "Not enough Marks.", nil
	end
	return true, nil, total
end

-- Charge a purchase and count it toward stock and reputation.
local function record(
	account: Account,
	id: TraderId,
	itemId: string,
	count: number,
	total: number,
	now: number
)
	local state = Trading.state(account, id, now)
	account.marks -= total
	state.spent += total
	state.bought[itemId] = (state.bought[itemId] or 0) + count
	state.level = math.max(state.level, Trading.levelForSpent(state.spent))
end

-- Buy `count` units of `itemId`. All or nothing: if the stash can't hold every
-- stack, nothing is placed and nothing is charged. Returns the total paid.
function Trading.buy(
	account: Account,
	id: TraderId,
	itemId: string,
	count: number,
	now: number,
	makeItem: MakeItem
): (boolean, string?, number?)
	local ok, reason, total = Trading.checkBuy(account, id, itemId, count, now)
	if not ok or total == nil then
		return false, reason, nil
	end
	local def = Items.getOrError(itemId)
	local placed: { string } = {}
	local remaining = count
	while remaining > 0 do
		local stack = math.min(remaining, def.maxStack)
		local made, item = pcall(makeItem, itemId, stack)
		if not made or Grid.autoPlace(account.stash, item) == nil then
			for _, uid in placed do
				Grid.remove(account.stash, uid)
			end
			return false, if made then "No room in the stash." else "Purchase failed.", nil
		end
		table.insert(placed, item.uid)
		remaining -= stack
	end
	record(account, id, itemId, count, total, now)
	return true, nil, total
end

-- Buy one weapon part from trader `id` and mount it on `weapon` (an item the
-- caller found in the player's own gear) at slot `path`, in one go. A part
-- already in that slot goes to the stash with everything mounted on it. All
-- or nothing: when the part doesn't fit, the old part has no room or the
-- purchase is refused, nothing changes. Returns the price paid.
function Trading.buyMod(
	account: Account,
	id: TraderId,
	itemId: string,
	now: number,
	makeItem: MakeItem,
	weapon: ItemInstance,
	path: string
): (boolean, string?, number?)
	local def = Items.get(itemId)
	if def == nil or def.category ~= "Mod" then
		return false, "Not a weapon part.", nil
	end
	local ok, reason, total = Trading.checkBuy(account, id, itemId, 1, now)
	if not ok or total == nil then
		return false, reason, nil
	end
	local without, old = WeaponMods.detach(weapon, path)
	local fits, why = WeaponMods.canAttach(without, path, itemId)
	if not fits then
		return false, if why then `Doesn't fit: {why}.` else "Doesn't fit.", nil
	end
	local made, part = pcall(makeItem, itemId, 1)
	if not made then
		return false, "Purchase failed.", nil
	end
	if old ~= nil and Grid.autoPlace(account.stash, old) == nil then
		return false, "No room in the stash for the part it replaces.", nil
	end
	weapon.mods = WeaponMods.attach(without, path, part).mods
	record(account, id, itemId, 1, total, now)
	return true, nil, total
end

-- Sell the stash item `uid` to trader `id`. Returns the Marks paid.
function Trading.sell(account: Account, id: TraderId, uid: string): (boolean, string?, number?)
	local entry = account.stash.entries[uid]
	if entry == nil then
		return false, "That item isn't in your stash.", nil
	end
	local price, reason = Trading.sellPrice(id, entry.item)
	if price == nil then
		return false, reason, nil
	end
	Grid.remove(account.stash, uid)
	account.marks += price
	return true, nil, price
end

return table.freeze(Trading)
