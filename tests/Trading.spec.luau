--!strict
local Grid = require("../src/shared/Grid")
local Items = require("../src/shared/Items")
local TraderStock = require("../src/shared/TraderStock")
local Trading = require("../src/shared/Trading")
local Types = require("../src/shared/Types")
local WeaponMods = require("../src/shared/WeaponMods")
local T = require("./TestKit")

local NOW = 1_000_000

local function account(marks: number, w: number?, h: number?): Trading.Account
	return { marks = marks, stash = Grid.new(w or 10, h or 10), traders = {} }
end

-- Uids stay unique across every maker in this spec.
local n = 0
local function maker(): Trading.MakeItem
	return function(defId: string, stack: number): Types.ItemInstance
		n += 1
		return { uid = `u{n}`, defId = defId, stack = stack, foundInRaid = false }
	end
end

local function item(uid: string, defId: string, stack: number?): Types.ItemInstance
	return { uid = uid, defId = defId, stack = stack or 1, foundInRaid = false }
end

local function priceOf(id: TraderStock.TraderId, itemId: string): number
	return TraderStock.price(id, assert(TraderStock.find(id, itemId)))
end

return {
	{
		name = "every trader has level 1 stock and only sells known items",
		run = function()
			for _, id in TraderStock.IDS do
				T.truthy(#TraderStock.offersAt(id, 1) > 0, `{id} sells at level 1`)
				local t = TraderStock.get(id)
				T.truthy(t.sellFactor > 0 and t.sellFactor < 1, `{id} sell factor`)
				for _, o in t.offers do
					local def = Items.getOrError(o.id)
					T.truthy(def.basePrice > 0, `{o.id} has a price`)
				end
			end
			T.eq(TraderStock.get("broker").buys, nil, "Broker buys anything")
		end,
	},
	{
		name = "buy-back is always below the sale price (no buy/sell loop)",
		run = function()
			for _, id in TraderStock.IDS do
				for _, o in TraderStock.get(id).offers do
					local buy = TraderStock.price(id, o)
					for _, seller in TraderStock.IDS do
						local paid = Trading.sellPrice(seller, item("x", o.id))
						T.truthy(paid == nil or paid < buy, `{o.id} sells to {seller} for {paid} vs {buy}`)
					end
				end
			end
		end,
	},
	{
		name = "bought weapons (with factory parts) sell back for less",
		run = function()
			for _, o in TraderStock.get("quartermaster").offers do
				if Items.getOrError(o.id).category == "Weapon" then
					local gun = item("g", o.id)
					local k = 0
					WeaponMods.installDefaults(gun, function(partId: string): Types.ItemInstance
						k += 1
						return item(`p{k}`, partId)
					end)
					local buy = TraderStock.price("quartermaster", o)
					for _, seller in TraderStock.IDS do
						local paid = Trading.sellPrice(seller, gun)
						T.truthy(paid == nil or paid < buy, `{o.id} to {seller}: {paid} vs {buy}`)
					end
				end
			end
		end,
	},
	{
		name = "rep levels from spending",
		run = function()
			T.eq(Trading.levelForSpent(0), 1)
			T.eq(Trading.levelForSpent(Trading.REP_THRESHOLDS[2] - 1), 1)
			T.eq(Trading.levelForSpent(Trading.REP_THRESHOLDS[2]), 2)
			T.eq(Trading.levelForSpent(Trading.REP_THRESHOLDS[4] * 10), 4)
		end,
	},
	{
		name = "buy puts the item in the stash, charges and records spending",
		run = function()
			local a = account(100_000)
			local ok, reason, total = Trading.buy(a, "doc_ilse", "bandage", 2, NOW, maker())
			T.truthy(ok, reason)
			T.eq(total, priceOf("doc_ilse", "bandage") * 2, "total")
			T.eq(a.marks, 100_000 - (total :: number), "charged")
			T.eq(Grid.count(a.stash), 2, "two bandages")
			T.eq(a.traders.doc_ilse.spent, total, "spent")
			T.eq(a.traders.doc_ilse.level, 1)
		end,
	},
	{
		name = "stackables are split into full stacks",
		run = function()
			local a = account(1_000_000)
			local ok = Trading.buy(a, "quartermaster", "ammo_556_fmj", 150, NOW, maker())
			T.truthy(ok)
			local total = 0
			for _, entry in a.stash.entries do
				T.truthy(entry.item.stack <= 60, "stack size")
				total += entry.item.stack
			end
			T.eq(total, 150)
			T.eq(Grid.count(a.stash), 3)
		end,
	},
	{
		name = "buy refusals change nothing",
		run = function()
			-- Not enough Marks.
			local poor = account(10)
			local ok, reason = Trading.buy(poor, "doc_ilse", "bandage", 1, NOW, maker())
			T.falsy(ok)
			T.eq(reason, "Not enough Marks.")
			T.eq(poor.marks, 10)
			T.eq(Grid.count(poor.stash), 0)
			-- Level too low.
			local a = account(10_000_000)
			ok, reason = Trading.buy(a, "quartermaster", "helmet_ridge6", 1, NOW, maker())
			T.falsy(ok)
			T.truthy(string.find(reason or "", "level 4") ~= nil, reason)
			-- Not sold here, bad counts.
			T.falsy((Trading.buy(a, "doc_ilse", "ar556_sentry", 1, NOW, maker())))
			T.falsy((Trading.buy(a, "doc_ilse", "bandage", 0, NOW, maker())))
			T.falsy((Trading.buy(a, "doc_ilse", "bandage", 1.5, NOW, maker())))
			T.falsy((Trading.buy(a, "doc_ilse", "bandage", Trading.MAX_UNITS + 1, NOW, maker())))
			T.eq(a.marks, 10_000_000)
			T.eq(Grid.count(a.stash), 0)
		end,
	},
	{
		name = "a full stash refuses the whole purchase (no partial stacks)",
		run = function()
			-- Room for exactly one 1x1 item.
			local a = account(1_000_000, 1, 1)
			local ok, reason = Trading.buy(a, "doc_ilse", "bandage", 2, NOW, maker())
			T.falsy(ok)
			T.eq(reason, "No room in the stash.")
			T.eq(Grid.count(a.stash), 0, "rolled back")
			T.eq(a.marks, 1_000_000, "not charged")
			T.eq(a.traders.doc_ilse.spent, 0, "no rep")
			-- An item factory that fails also rolls back.
			local calls = 0
			local flaky: Trading.MakeItem = function(defId, stack)
				calls += 1
				if calls > 1 then
					error("boom")
				end
				return item("f1", defId, stack)
			end
			local b = account(1_000_000)
			ok = Trading.buy(b, "doc_ilse", "bandage", 2, NOW, flaky)
			T.falsy(ok)
			T.eq(Grid.count(b.stash), 0, "factory failure rolled back")
			T.eq(b.marks, 1_000_000)
		end,
	},
	{
		name = "stock limits per restock",
		run = function()
			local a = account(10_000_000)
			local offer = assert(TraderStock.find("doc_ilse", "splint"))
			local stock = assert(offer.stock, "offer has a stock limit")
			local first = math.min(stock, Trading.MAX_UNITS)
			local ok, why = Trading.buy(a, "doc_ilse", "splint", first, NOW, maker())
			T.truthy(ok, why)
			if stock > first then
				T.truthy(
					(Trading.buy(a, "doc_ilse", "splint", stock - first, NOW, maker())),
					"rest of the shelf"
				)
			end
			local again, reason = Trading.buy(a, "doc_ilse", "splint", 1, NOW + 10, maker())
			T.falsy(again)
			T.eq(reason, "Sold out until the restock.")
			-- After the restock the shelf is full again.
			local later = Trading.buy(a, "doc_ilse", "splint", 1, NOW + Trading.RESTOCK_SECONDS + 1, maker())
			T.truthy(later, "restocked")
		end,
	},
	{
		name = "spending raises the level and unlocks stock",
		run = function()
			local a = account(100_000_000, 10, 200)
			T.eq(Trading.state(a, "quartermaster", NOW).level, 1)
			-- Spend past the level 2 threshold with class 2 gear.
			local spent = 0
			local n = 0
			while spent < Trading.REP_THRESHOLDS[2] do
				n += 1
				local ok, reason, total = Trading.buy(a, "quartermaster", "rig_bandolier", 1, NOW, maker())
				T.truthy(ok, reason)
				spent += total :: number
				T.truthy(n < 100, "loop guard")
			end
			T.eq(a.traders.quartermaster.level, 2)
			local ok = Trading.buy(a, "quartermaster", "ar556_sentry", 1, NOW, maker())
			T.truthy(ok, "level 2 offer unlocked")
			-- Other traders are unaffected.
			T.eq(Trading.state(a, "tinker", NOW).level, 1)
			-- A stored level (from a quest) is never lowered by spending.
			a.traders.tinker.level = 3
			Trading.buy(a, "tinker", "duct_tape", 1, NOW, maker())
			T.eq(a.traders.tinker.level, 3)
		end,
	},
	{
		name = "older or broken trader entries are repaired",
		run = function()
			local a = account(0)
			a.traders.broker = ({ level = 9 } :: any) :: Trading.TraderState
			local s = Trading.state(a, "broker", NOW)
			T.eq(s.level, 4)
			T.eq(s.spent, 0)
			T.truthy(type(s.bought) == "table")
		end,
	},
	{
		name = "sell prices: categories, condition, mods and contents",
		run = function()
			local bandage = item("b", "bandage")
			T.truthy(Trading.sellPrice("doc_ilse", bandage) ~= nil, "Doc buys meds")
			local none, why = Trading.sellPrice("tinker", bandage)
			T.eq(none, nil)
			T.truthy(why ~= nil, "reason")
			-- Broker takes anything but pays less than a specialist.
			local doc = Trading.sellPrice("doc_ilse", bandage) :: number
			local broker = Trading.sellPrice("broker", bandage) :: number
			T.truthy(broker < doc, "broker pays less for meds")
			-- ...and more for valuables.
			local watch = item("w", "old_watch")
			T.eq(Trading.sellPrice("quartermaster", watch), nil)
			T.eq(Trading.sellPrice("broker", watch), math.floor(35_000 * 0.65))
			-- Worn armor is worth less.
			local vest = item("v", "vest_soft")
			local fresh = Trading.sellPrice("quartermaster", vest) :: number
			vest.durability = 0
			local worn = Trading.sellPrice("quartermaster", vest) :: number
			T.truthy(worn < fresh, "worn armor")
			T.eq(worn, math.floor(24_000 * Trading.WORN_FACTOR * 0.55))
			-- Used meds are worth less.
			local kit = item("k", "medkit_field")
			local full = Trading.sellPrice("doc_ilse", kit) :: number
			kit.resource = 1
			T.truthy((Trading.sellPrice("doc_ilse", kit) :: number) < full, "used medkit")
			-- Stacks count every unit.
			T.eq(
				Trading.sellPrice("quartermaster", item("a", "ammo_556_fmj", 60)),
				math.floor(180 * 60 * 0.55),
				"ammo stack"
			)
			-- Installed parts add value.
			local gun = item("g", "p9_warden")
			local bare = Trading.sellPrice("quartermaster", gun) :: number
			gun.mods = { muzzle = item("s", "supp_9_45") }
			T.truthy((Trading.sellPrice("quartermaster", gun) :: number) > bare, "suppressor adds value")
			-- Bags must be empty; secure box and loose Marks.
			local pack = item("p", "daypack")
			pack.contents = Grid.new(2, 2)
			T.truthy(Trading.sellPrice("quartermaster", pack) ~= nil, "empty bag")
			Grid.place(
				pack.contents :: Types.GridState,
				item("in", "bandage"),
				{ x = 0, y = 0, rotated = false }
			)
			local full2, msg = Trading.sellPrice("quartermaster", pack)
			T.eq(full2, nil)
			T.eq(msg, "Empty it first.")
			T.eq(Trading.sellPrice("broker", item("sc", "secure_box_s")), nil, "worthless")
			T.eq(Trading.sellPrice("doc_ilse", item("m", "marks", 500)), 500, "cash in")
		end,
	},
	{
		name = "sell removes the stash item and pays; refusals keep it",
		run = function()
			local a = account(0)
			local watch = item("w", "old_watch")
			Grid.autoPlace(a.stash, watch)
			local ok, reason = Trading.sell(a, "doc_ilse", "w")
			T.falsy(ok)
			T.truthy(reason ~= nil)
			T.eq(Grid.count(a.stash), 1, "kept")
			T.eq(a.marks, 0)
			local sold, _, price = Trading.sell(a, "broker", "w")
			T.truthy(sold)
			T.eq(a.marks, price)
			T.eq(Grid.count(a.stash), 0, "removed")
			-- Unknown uid, or the same uid twice.
			T.falsy((Trading.sell(a, "broker", "w")))
			T.falsy((Trading.sell(a, "broker", "nope")))
		end,
	},
	{
		name = "view lists all traders with locks and stock",
		run = function()
			local a = account(5_000)
			local view = Trading.view(a, NOW)
			T.eq(view.marks, 5_000)
			T.eq(#view.traders, #TraderStock.IDS)
			for _, t in view.traders do
				T.eq(t.level, 1)
				T.eq(t.nextLevelAt, Trading.REP_THRESHOLDS[2])
				for _, o in t.offers do
					T.eq(o.locked, o.level > 1, `{o.id} lock`)
					T.truthy(o.maxCount >= 1)
				end
			end
			T.truthy(Trading.isTrader("broker"))
			T.falsy(Trading.isTrader("nobody"))
			T.falsy(Trading.isTrader(5))
		end,
	},
}
