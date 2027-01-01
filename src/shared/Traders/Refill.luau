--!strict
-- Every magazine somebody has on them full again with one click: with the rounds from
-- their stash, and what is missing there is bought. Each gets more of what is in it;
-- an empty one what the others of its caliber have.
local Deals = require("./Deals")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Labels = require("../Inventory/Labels")
local OutfitShop = require("./OutfitShop")
local Packed = require("../Raid/Packed")
local PartShop = require("./PartShop")

type Item = Items.Item

export type Plan = {
	open: number, -- magazines that aren't full, and guns that are loaded round by round
	rounds: number, -- that would go in
	lacks: number, -- and that are nowhere to be had
	bought: number, -- of them have to be bought
	price: number,
}

local Refill = {}

type Open = { item: Item, caliber: string, needs: number }

local function opened(person: Item): ({ Open }, { [string]: string })
	local all: { Item } = {}
	Inventory.walk(person, function(item)
		local def = Items.get(item.id)
		if def and (def.magazine or def.holds) then
			table.insert(all, item)
		end
		return false
	end)
	-- Always in the same order: a copy goes through its slots in another one, and
	-- then the price that was shown would not be the one that is paid.
	table.sort(all, function(a: Item, b: Item): boolean
		return a.uid < b.uid
	end)
	local list: { Open } = {}
	local usual: { [string]: string }, most = {}, {} :: { [string]: number }
	for _, item in all do
		local def = Items.get(item.id) :: Items.Def
		local takes = def.magazine or def.holds
		if takes then
			local rounds: { string } = item.rounds or {}
			if #rounds > (most[takes.caliber] or 0) then
				most[takes.caliber], usual[takes.caliber] = #rounds, rounds[#rounds]
			end
			if #rounds < takes.size then
				table.insert(list, { item = item, caliber = takes.caliber, needs = takes.size - #rounds })
			end
		end
	end
	return list, usual
end

-- Loose stacks in the stash, by kind.
local function loose(stash: Item, id: string): { Item }
	local list: { Item } = {}
	Inventory.walk(stash, function(item)
		if item.id == id and not Labels.locked(item) then
			table.insert(list, item)
		end
		return false
	end)
	return list
end

-- Kinds of a caliber from the one there is most of in the stash, then the cheapest to buy.
local function kinds(stash: Item, caliber: string, shop: { [string]: PartShop.Sold }): { string }
	local has: { [string]: number } = {}
	Inventory.walk(stash, function(item)
		local def = Items.get(item.id)
		if def and def.ammo and def.ammo.caliber == caliber and not Labels.locked(item) then
			has[item.id] = (has[item.id] or 0) + Inventory.count(item)
		end
		return false
	end)
	local list: { string } = {}
	for _, def in Items.list do
		if
			def.ammo
			and def.ammo.caliber == caliber
			and (has[def.id] or shop[def.id] and shop[def.id].can)
		then
			table.insert(list, def.id)
		end
	end
	table.sort(list, function(a: string, b: string): boolean
		local first, second = has[a] or 0, has[b] or 0
		if first ~= second then
			return first > second
		end
		local one, two = shop[a], shop[b]
		local cheap, dear = if one then one.price else math.huge, if two then two.price else math.huge
		return if cheap == dear then a < b else cheap < dear
	end)
	return list
end

-- Does it to what it is given: try it on copies first.
local function fill(
	person: Item,
	account: Deals.Account,
	now: number,
	newUid: Inventory.NewUid,
	pays: boolean,
	only: string? -- this magazine
): Plan
	local list, usual = opened(person)
	if only then
		local one: { Open } = {}
		for _, open in list do
			if open.item.uid == only then
				table.insert(one, open)
			end
		end
		list = one
	end
	local plan: Plan = { open = #list, rounds = 0, lacks = 0, bought = 0, price = 0 }
	if #list == 0 then
		return plan
	end
	local buys: { OutfitShop.Buy } = {}
	local sell = OutfitShop.seller(account, now, newUid, buys, pays)
	local shop = PartShop.list(account.stash, account.traders, account.progress, now, true)
	for _, open in list do
		local left = open.needs
		local function pour(from: Item, stack: Item)
			local count = math.min(left, Inventory.count(stack))
			if count > 0 and Inventory.loadMagazine(person, open.item.uid, stack.uid, count, from) == nil then
				left -= count
			end
		end
		local function try(id: string)
			for _, stack in loose(account.stash, id) do
				pour(account.stash, stack)
			end
			if left > 0 then
				local counter = Inventory.new("@stash", newUid())
				for _, stack in sell(id, left) do
					Inventory.add(counter, stack)
					pour(counter, stack)
				end
			end
		end
		local rounds: { string } = open.item.rounds or {}
		local first = rounds[#rounds] or usual[open.caliber]
		if first then
			try(first)
		end
		if left > 0 then
			for _, id in kinds(account.stash, open.caliber, shop) do
				if left > 0 and id ~= first then
					try(id)
				end
			end
		end
		plan.rounds += open.needs - left
		plan.lacks += left
	end
	for _, buy in buys do
		plan.bought += buy.count
		plan.price += buy.price
	end
	return plan
end

local function copyOf(account: Deals.Account): Deals.Account
	local records: { [string]: Deals.Record } = {}
	for id, record in account.traders do
		local copy = table.clone(record)
		copy.bought = table.clone(record.bought)
		records[id] = copy
	end
	return { stash = Inventory.copy(account.stash), traders = records, progress = account.progress }
end

function Refill.plan(person: Item, account: Deals.Account, now: number): Plan
	local made = 0
	return fill(Inventory.copy(person), copyOf(account), now, function()
		made += 1
		return `fill_{made}`
	end, false)
end

-- All of it, or nothing when the money isn't enough.
function Refill.go(person: Item, account: Deals.Account, now: number, newUid: Inventory.NewUid): string?
	local plan = Refill.plan(person, account, now)
	if plan.rounds == 0 then
		return nil
	elseif plan.price > Deals.has(account.stash, "marks") then
		return "money"
	end
	fill(person, account, now, newUid, true)
	return nil
end

-- Something to treat a wound with, or something to load the gun with again.
export type Fix = Packed.Fix
local CARE = "bandage"
local LOADS = 2 -- for a gun that is loaded round by round: so many times full

-- The best of these in the stash, out of it. Not what is locked or sits in something.
local function fetch(stash: Item, rate: (item: Item) -> number?): Item?
	local best: Item?, most = nil, -math.huge
	Inventory.walk(stash, function(item)
		local rating = rate(item)
		if rating and rating > most and not Labels.locked(item) then
			local place = Inventory.find(stash, item.uid)
			if place and place.slot == nil then
				best, most = item, rating
			end
		end
		return false
	end)
	return if best then Inventory.remove(stash, best.uid) else nil
end

-- Does one of them to what it is given and says what it costs, or nil when it can't.
local function pack(
	person: Item,
	account: Deals.Account,
	now: number,
	newUid: Inventory.NewUid,
	what: Fix,
	pays: boolean
): number?
	local buys: { OutfitShop.Buy } = {}
	local sell = OutfitShop.seller(account, now, newUid, buys, pays)
	local function paid(): number
		local price = 0
		for _, buy in buys do
			price += buy.price
		end
		return price
	end
	if what == "care" then
		-- The cheapest there is: the dear things are for somebody to choose.
		local item = fetch(account.stash, function(item)
			local def = Items.get(item.id)
			local fixes = def and def.medical and def.medical.fixes
			return if def and fixes and table.find(fixes :: { string }, "lightBleed") then -def.price else nil
		end) or sell(CARE, 1)[1]
		return if item and Inventory.stow(person, item) == nil then paid() else nil
	end
	local worn: { [string]: Item } = person.parts or {}
	local gun: Item? = worn.primary or worn.secondary or worn.holster
	local def = if gun then Items.get(gun.id) else nil
	if gun == nil or def == nil then
		return nil
	end
	local function reach(item: Item): Item?
		local left = Inventory.add(worn.rig or person, item)
		return if left then Inventory.add(person, left) else nil
	end
	local holds = def.holds
	if holds then
		local rounds: { string } = gun.rounds or {}
		local shop = PartShop.list(account.stash, account.traders, account.progress, now, true)
		local id = rounds[#rounds] or kinds(account.stash, holds.caliber, shop)[1]
		local left = holds.size * LOADS
		if id == nil then
			return nil
		end
		for _, stack in loose(account.stash, id) do
			local some = math.min(left, Inventory.count(stack))
			if some > 0 then
				local part = Inventory.copy(stack)
				part.uid, part.count = newUid(), some
				if some == Inventory.count(stack) then
					Inventory.remove(account.stash, stack.uid)
				else
					stack.count = Inventory.count(stack) - some
				end
				left -= some
				if reach(part) then
					return nil
				end
			end
		end
		for _, stack in if left > 0 then sell(id, left) else {} do
			left -= Inventory.count(stack)
			if reach(stack) then
				return nil
			end
		end
		return if left < holds.size * LOADS then paid() else nil
	end
	local inside = gun.parts and gun.parts.magazine
	local mag = fetch(account.stash, function(item)
		local own = Items.get(item.id)
		local fits = own and own.magazine and table.find(own.magazine.fits, gun.id)
		-- The fullest, and of those one like the one in the gun.
		return if fits
			then #(item.rounds or {}) + (if inside and inside.id == item.id then 0.5 else 0)
			else nil
	end)
	if mag == nil and inside then
		mag = sell(inside.id, 1)[1]
	end
	if mag == nil or reach(mag) then
		return nil
	end
	local plan = fill(person, account, now, newUid, pays, mag.uid)
	return if #(mag.rounds or {}) > 0 then paid() + plan.price else nil
end

-- What is missing on them and can be had, with what it costs.
export type Fixes = { [Fix]: number }

function Refill.fixes(person: Item, account: Deals.Account, now: number): Fixes
	local list: Fixes = {}
	for _, lack in Packed.of(person).lacks do
		local what = lack.fix
		if what then
			local made = 0
			list[what] = pack(Inventory.copy(person), copyOf(account), now, function()
				made += 1
				return `pack_{made}`
			end, what, false) :: any
		end
	end
	return list
end

-- It, or nothing when it can't be paid.
function Refill.fix(
	person: Item,
	account: Deals.Account,
	now: number,
	newUid: Inventory.NewUid,
	what: Fix
): string?
	local price = Refill.fixes(person, account, now)[what]
	if price == nil then
		return "gone"
	elseif price > Deals.has(account.stash, "marks") then
		return "money"
	end
	pack(person, account, now, newUid, what, true)
	return nil
end

return Refill
