--!strict
local Ammo = require("../src/shared/Ammo")
local Ballistics = require("../src/shared/Ballistics")
local Grid = require("../src/shared/Grid")
local Gunsmith = require("../src/shared/Gunsmith")
local TraderStock = require("../src/shared/TraderStock")
local Trading = require("../src/shared/Trading")
local Types = require("../src/shared/Types")
local WeaponMods = require("../src/shared/WeaponMods")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

type ItemInstance = Types.ItemInstance

local function near(actual: number, expected: number, label: string, tolerance: number?)
	if math.abs(actual - expected) > (tolerance or 1e-6) then
		error(`{label}: expected {expected}, got {actual}`, 2)
	end
end

local function item(uid: string, defId: string): ItemInstance
	return { uid = uid, defId = defId, stack = 1, foundInRaid = false }
end

local function rowOf(rows: { Gunsmith.Row }, key: string): Gunsmith.Row
	for _, r in rows do
		if r.key == key then
			return r
		end
	end
	error(`no row {key}`)
end

local n = 0
local function maker(): Trading.MakeItem
	return function(defId: string, stack: number): ItemInstance
		n += 1
		return { uid = `g{n}`, defId = defId, stack = stack, foundInRaid = false }
	end
end

local NOW = 1_000_000

return {
	{
		name = "sheet reads the weapon, its round and its parts",
		run = function()
			local weapon = WeaponMods.build("ar556_sentry")
			local stats = assert(Weapons.get("ar556_sentry"), "ar556_sentry")
			local ammoId = assert(Gunsmith.ammoOf(weapon), "a round for 5.56")
			local ammo = assert(Ammo.get(ammoId), ammoId)
			local sheet = Gunsmith.sheet(weapon)
			local handling = WeaponMods.aggregate(weapon)
			near(sheet.velocity, ammo.velocity * handling.velocity * 0.28, "velocity m/s")
			T.truthy(sheet.range > 0 and sheet.range <= stats.range * 0.28 + 1e-6, "range within the cutoff")
			T.eq(sheet.rpm, stats.rpm, "rpm")
			near(sheet.reloadEmpty, stats.reloadTime + stats.chamberTime, "empty reload")
			near(sheet.mass, handling.weight, "mass without a magazine")
			-- The chambered round wins.
			local loaded = table.clone(weapon)
			loaded.chambered = "ammo_556_ap"
			T.eq(Gunsmith.ammoOf(loaded), "ammo_556_ap", "chambered round")
		end,
	},
	{
		name = "rows compare A > B with better / worse per stat",
		run = function()
			local base = WeaponMods.build("ar556_sentry")
			local suppressed = WeaponMods.build("ar556_sentry", { ["barrel/muzzle"] = "supp_556" })
			local a = Gunsmith.sheet(base)
			local b = Gunsmith.sheet(suppressed)
			local rows = Gunsmith.rows(b, a)
			local mass = rowOf(rows, "mass")
			T.truthy(mass.before ~= nil, "mass changed")
			T.eq(mass.good, false, "heavier is worse")
			T.eq(rowOf(rows, "rpm").before, nil, "rpm unchanged")
			T.eq(rowOf(rows, "rpm").good, nil, "no verdict when unchanged")
			-- No base: no comparisons at all.
			for _, r in Gunsmith.rows(a, nil) do
				T.eq(r.before, nil, `{r.key} has no before`)
				local f = r.fraction
				T.truthy(f == nil or (f >= 0 and f <= 1), `{r.key} bar in 0..1`)
			end
			-- Lower is better for dispersion, higher for velocity.
			local d, good = Gunsmith.compare(2, 1.5, true)
			near(d, -0.5, "delta")
			T.eq(good, true, "less dispersion is better")
			local _, faster = Gunsmith.compare(800, 750, false, 0)
			T.eq(faster, false, "slower is worse")
			local _, same = Gunsmith.compare(1.001, 1.002, true, 2)
			T.eq(same, nil, "rounds equal")
		end,
	},
	{
		name = "damage curves follow the ballistics rules and drop at the range",
		run = function()
			local ammo = assert(Ammo.get("ammo_556_fmj"), "fmj")
			near(Gunsmith.expectedDamage(ammo, 0), ammo.damage, "bare flesh")
			-- Expected damage matches Ballistics.resolve averaged over the roll.
			local armor: Types.ArmorDef = { class = 4, durability = 50, zones = { "thorax" } }
			local through = Ballistics.resolve(ammo, "thorax", { def = armor, durability = 50 }, function()
				return 0
			end)
			local stopped = Ballistics.resolve(ammo, "thorax", { def = armor, durability = 50 }, function()
				return 0.999
			end)
			local chance = math.clamp(0.5 + (ammo.penetration - 40) / 20, 0.03, 0.97)
			near(
				Gunsmith.expectedDamage(ammo, 4),
				chance * through.bodyDamage + (1 - chance) * stopped.bodyDamage,
				"class 4"
			)
			local graph = Gunsmith.curves("ammo_556_fmj", 400, 8)
			T.eq(#graph.curves, #Gunsmith.ARMOR_CLASSES, "one curve per class")
			near(graph.top, ammo.damage, "top is the bare-flesh damage")
			local prev = math.huge
			for _, c in graph.curves do
				T.eq(#c.points, 9, "samples + the drop")
				T.truthy(c.damage <= prev, "stronger armor never lets more through")
				prev = c.damage
				local last = c.points[#c.points]
				near(last.x, 400, "drop at the range")
				near(last.y, 0, "drops to zero")
				near(c.points[1].x, 0, "starts at the muzzle")
			end
			-- Buckshot counts every pellet.
			local buck = Ammo.forCaliber("12g")[1]
			if buck ~= nil then
				near(Gunsmith.expectedDamage(buck, 0), buck.damage * Ammo.pelletCount(buck), "pellets")
			end
			local fx, fy = Gunsmith.plot({ x = 200, y = 22 }, 400, 44)
			near(fx, 0.5, "plot x")
			near(fy, 0.5, "plot y")
		end,
	},
	{
		name = "ticks and projection",
		run = function()
			local ticks = Gunsmith.ticks(543, 7)
			T.eq(#ticks, 8, "count + 1 ticks")
			T.eq(ticks[1], 0, "from zero")
			T.eq(ticks[8], 543, "to max")
			-- Straight ahead lands in the middle; up is up; behind is hidden.
			local x, y, visible = Gunsmith.project(0, 0, -10, 30, 800, 400)
			near(x, 400, "centre x")
			near(y, 200, "centre y")
			T.truthy(visible, "in front")
			local _, upY = Gunsmith.project(0, 1, -10, 30, 800, 400)
			T.truthy(upY < 200, "up goes up the screen")
			local rightX = Gunsmith.project(1, 0, -10, 30, 800, 400)
			T.truthy(rightX > 400, "right goes right")
			local _, _, behind = Gunsmith.project(0, 0, 5, 30, 800, 400)
			T.falsy(behind, "behind the camera")
			-- The frame edge: a point at the edge of the vertical FOV hits y = 0.
			local _, edgeY = Gunsmith.project(0, 10 * math.tan(math.rad(15)), -10, 30, 800, 400)
			near(edgeY, 0, "top edge", 1e-4)
		end,
	},
	{
		name = "options: None first, fitted, owned that fit, cheapest trader offers",
		run = function()
			local weapon = WeaponMods.build("ar556_sentry")
			local owned: { Gunsmith.Owned } = {
				{ item = item("o1", "optic_rd_pip"), fromId = "stash" },
				{ item = item("o2", "supp_308"), fromId = "stash" }, -- wrong thread
				{ item = item("o3", "tac_light"), fromId = "backpack" }, -- not an optic
			}
			local offers: { Gunsmith.Offer } = {
				{ traderId = "tinker", id = "optic_rd_pip", price = 100 }, -- already owned
				{ traderId = "tinker", id = "optic_holo_box", price = 900 },
				{ traderId = "broker", id = "optic_holo_box", price = 700 },
				{ traderId = "tinker", id = "optic_dot_micro", price = 500 },
				{ traderId = "tinker", id = "supp_556", price = 50 }, -- not an optic
			}
			local list = Gunsmith.options(weapon, "optic", owned, offers)
			T.eq(list[1].kind, "none", "None first")
			T.eq(list[2].kind, "owned", "owned next (slot empty: nothing fitted)")
			T.eq((list[2].item :: ItemInstance).uid, "o1", "the owned dot")
			T.eq(list[3].defId, "optic_dot_micro", "cheapest trader part first")
			T.eq(list[4].defId, "optic_holo_box", "then the holo")
			T.eq(list[4].traderId, "broker", "from the cheaper trader")
			T.eq(list[4].price, 700, "at the cheaper price")
			T.eq(#list, 4, "nothing that doesn't fit")
			-- A filled slot lists its part as installed.
			local stockList = Gunsmith.options(weapon, "stock", {}, {
				{ traderId = "tinker", id = "stock_sentry_std", price = 10 },
				{ traderId = "tinker", id = "stock_light_wire", price = 10 },
			})
			T.eq(stockList[2].kind, "installed", "fitted stock")
			T.eq(stockList[2].defId, "stock_sentry_std", "fitted id")
			T.eq(#stockList, 3, "the fitted part isn't offered again")
		end,
	},
	{
		name = "cart: one part per slot, parents first, totals, previews",
		run = function()
			local weapon = WeaponMods.build("ar556_sentry")
			local cart: { Gunsmith.CartEntry } = {}
			cart = Gunsmith.addToCart(
				cart,
				{ path = "barrel/muzzle", defId = "supp_556", traderId = "tinker", price = 300 }
			)
			cart = Gunsmith.addToCart(
				cart,
				{ path = "optic", defId = "optic_holo_box", traderId = "tinker", price = 900 }
			)
			cart = Gunsmith.addToCart(
				cart,
				{ path = "optic", defId = "optic_dot_micro", traderId = "tinker", price = 500 }
			)
			T.eq(#cart, 2, "a new pick replaces the old one")
			local ordered = Gunsmith.cartOrder(cart)
			T.eq(ordered[1].path, "optic", "shallow first")
			local total, count, affordable = Gunsmith.cartTotal(cart, 700)
			T.eq(total, 800, "total")
			T.eq(count, 2, "count")
			T.falsy(affordable, "700 doesn't cover 800")
			local _, _, unknown = Gunsmith.cartTotal(cart, nil)
			T.truthy(unknown, "unknown marks never block")
			local build, kept = Gunsmith.applyCart(weapon, cart)
			T.eq(#kept, 2, "both fit")
			T.eq(
				(WeaponMods.partAt(build, "optic") :: ItemInstance).defId,
				"optic_dot_micro",
				"optic planned"
			)
			T.eq(
				(WeaponMods.partAt(build, "barrel/muzzle") :: ItemInstance).defId,
				"supp_556",
				"muzzle planned"
			)
			T.eq(WeaponMods.partAt(weapon, "optic"), nil, "the real weapon is untouched")
			-- A barrel swap with a muzzle on it: removing the barrel entry takes the muzzle entry too.
			local nested = Gunsmith.addToCart(
				cart,
				{ path = "barrel", defId = "barrel_sentry_18", traderId = "tinker", price = 1 }
			)
			nested = Gunsmith.removeFromCart(nested, "barrel")
			T.eq(#nested, 1, "barrel and its muzzle gone")
			T.eq(nested[1].path, "optic", "optic stays")
			-- Entries that no longer fit are dropped.
			local _, pruned = Gunsmith.applyCart(
				weapon,
				{ { path = "optic", defId = "supp_556", traderId = "tinker", price = 1 } }
			)
			T.eq(#pruned, 0, "a suppressor isn't an optic")
			-- Preview None empties the slot; a part that doesn't fit gives nil.
			local bare = assert(Gunsmith.preview(weapon, "stock", nil), "empty preview")
			T.eq(WeaponMods.partAt(bare, "stock"), nil, "stock off")
			T.eq(Gunsmith.preview(weapon, "stock", "supp_556"), nil, "doesn't fit")
		end,
	},
	{
		name = "Trading.buyMod buys and mounts in one go, old part to the stash",
		run = function()
			local account: Trading.Account = { marks = 1_000_000, stash = Grid.new(10, 10), traders = {} }
			local weapon = WeaponMods.build("ar556_sentry")
			local price =
				TraderStock.price("tinker", assert(TraderStock.find("tinker", "pg_sentry_ergo"), "offer"))
			local ok, reason, paid =
				Trading.buyMod(account, "tinker", "pg_sentry_ergo", NOW, maker(), weapon, "pistolgrip")
			T.truthy(ok, reason)
			T.eq(paid, price, "paid the offer price")
			T.eq(account.marks, 1_000_000 - price, "charged")
			T.eq((WeaponMods.partAt(weapon, "pistolgrip") :: ItemInstance).defId, "pg_sentry_ergo", "mounted")
			local inStash = 0
			for _, e in account.stash.entries do
				T.eq(e.item.defId, "pg_sentry_std", "the old grip went to the stash")
				inStash += 1
			end
			T.eq(inStash, 1, "one item in the stash")
			T.eq(account.traders.tinker.bought.pg_sentry_ergo, 1, "counted toward stock")
		end,
	},
	{
		name = "Trading.buyMod refuses without changing anything",
		run = function()
			local weapon = WeaponMods.build("ar556_sentry")
			local before = WeaponMods.flatten(weapon)
			local function same(label: string)
				local now = WeaponMods.flatten(weapon)
				for path, id in before do
					T.eq(now[path], id, `{label}: {path}`)
				end
			end
			-- Doesn't fit the slot.
			local rich: Trading.Account = { marks = 1_000_000, stash = Grid.new(10, 10), traders = {} }
			local ok = Trading.buyMod(rich, "tinker", "tac_light", NOW, maker(), weapon, "stock")
			T.falsy(ok, "a light isn't a stock")
			T.eq(rich.marks, 1_000_000, "not charged")
			same("wrong slot")
			-- Not enough Marks.
			local poor: Trading.Account = { marks = 1, stash = Grid.new(10, 10), traders = {} }
			T.falsy(
				(Trading.buyMod(poor, "tinker", "pg_sentry_ergo", NOW, maker(), weapon, "pistolgrip")),
				"poor"
			)
			same("poor")
			-- No room for the old part.
			local cramped: Trading.Account = { marks = 1_000_000, stash = Grid.new(1, 1), traders = {} }
			Grid.autoPlace(cramped.stash, item("filler", "ammo_556_fmj"))
			local fine, why =
				Trading.buyMod(cramped, "tinker", "pg_sentry_ergo", NOW, maker(), weapon, "pistolgrip")
			T.falsy(fine, "no room")
			T.truthy(why ~= nil and string.find(why, "room") ~= nil, `says why: {why}`)
			T.eq(cramped.marks, 1_000_000, "not charged")
			same("no room")
			-- Locked behind a level, and not a part at all.
			T.falsy(
				(Trading.buyMod(rich, "tinker", "optic_8x_long", NOW, maker(), weapon, "optic")),
				"level 4"
			)
			T.falsy(
				(Trading.buyMod(rich, "quartermaster", "ammo_556_fmj", NOW, maker(), weapon, "optic")),
				"not a part"
			)
			same("refusals")
		end,
	},
}
