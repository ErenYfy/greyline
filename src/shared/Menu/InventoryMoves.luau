--!strict
-- Turns what the player does with the mouse into one request to the server,
-- and says beforehand whether it will work.
local Deals = require("../Traders/Deals")
local Gunsmith = require("../Gunsmith")
local Grenades = require("../Grenades")
local Inventory = require("../Inventory")
local InventoryLayout = require("./InventoryLayout")
local Items = require("../Items")
local Labels = require("../Inventory/Labels")
local Market = require("../Economy/Market")
local Sheet = require("./Sheet")
local Traders = require("../Traders")
local Types = require("../Items/Types")

type Item = Types.Item

export type Ask = {
	name: string,
	args: { any },
	problem: string?, -- Menu/Reasons has the words for it
	item: Item?, -- what it is about
	onto: Item?, -- and what is in the way of it
}

local InventoryMoves = {}

-- On the body itself; what goes on a helmet is put there by hand.
local PLACES = {
	"primary",
	"secondary",
	"holster",
	"melee",
	"helmet",
	"headset",
	"eyes",
	"face",
	"armor",
	"rig",
	"backpack",
	"armband",
	"secure",
}

local function never(): string
	return "preview"
end

-- Puts it on instead of what is there. Both are copies.
local function swap(from: Item, item: Item, to: Item, holder: string, slot: string): string?
	local problem = Inventory.swap(from, item.uid, to, holder, slot :: Types.Slot)
	return if problem == "space" then "back" else problem
end

-- Puts a part on a gun: on the first free place it goes, else on one that
-- holds something else.
function InventoryMoves.fit(from: string, item: Item, to: string, gun: Item): Ask
	local problem: Inventory.Problem = "slot"
	local best: Gunsmith.Spot? = nil
	for _, spot in Gunsmith.spots(gun) do
		if spot.closed or (best and (best.item == nil or spot.item)) then
			continue
		end
		local why = Gunsmith.check(gun, spot.holder.uid, spot.slot.name, item)
		if why == nil then
			best = spot
		elseif why ~= "slot" then
			problem = why
		end
	end
	if best == nil then
		return { name = "fit", args = {}, problem = problem }
	end
	return {
		name = "fit",
		args = { from, item.uid, to, best.holder.uid, best.slot.name },
		problem = nil,
	}
end

local function drop(
	roots: { [string]: Item },
	from: string,
	item: Item,
	over: InventoryLayout.Tile?,
	drop: InventoryLayout.Drop?,
	count: number?
): Ask?
	local def = Items.get(item.id)
	if def == nil or roots[from] == nil then
		return nil
	end
	if over and over.item.uid ~= item.uid then
		local onto = over.item
		local ontoDef = Items.get(onto.id)
		local takes = ontoDef and (ontoDef.magazine or ontoDef.holds)
		if takes and def.ammo then
			local room = takes.size - #(onto.rounds or {})
			local amount = math.min(count or Inventory.count(item), room)
			local problem: Inventory.Problem? = if takes.caliber ~= def.ammo.caliber
				then "caliber"
				elseif amount < 1 then "full"
				else nil
			return {
				name = "load",
				args = { over.root, onto.uid, item.uid, amount, if from == over.root then nil else from },
				problem = problem,
			}
		end
		if ontoDef and ontoDef.gun and ontoDef.holds == nil and def.magazine then
			drop = {
				zone = nil :: any,
				target = { holder = onto.uid, slot = "magazine" :: Types.Slot } :: Inventory.Target,
			}
		elseif ontoDef and ontoDef.gun and def.part and Gunsmith.moddable(onto.id) then
			local ask = InventoryMoves.fit(from, item, over.root, onto)
			if ask.problem == nil and roots[over.root] then
				-- A gun can get bigger, and there has to be room for what comes off.
				local args: { any } = ask.args
				local fromCopy = Inventory.copy(roots[from])
				local toCopy = if over.root == from then fromCopy else Inventory.copy(roots[over.root])
				ask.problem = Inventory.fit(fromCopy, item.uid, toCopy, args[4], args[5])
			end
			return ask
		elseif onto.id == item.id and def.stack > 1 then
			return {
				name = "merge",
				args = { from, item.uid, over.root, onto.uid, count },
				problem = if Inventory.count(onto) >= def.stack then "full" else nil,
			}
		elseif ontoDef and ontoDef.grids and not (over.slot and table.find(def.slots, over.slot :: any)) then
			-- Dropped on a closed bag: it goes inside.
			local spot = Inventory.spot(onto, item)
			if Inventory.contains(item, onto.uid) then
				return { name = "move", args = {}, problem = "inside" }
			elseif spot == nil then
				local wrong = not Inventory.kept(onto, item)
				return { name = "move", args = {}, problem = if wrong then "kind" else "space" }
			end
			local problem: Inventory.Problem? = if Inventory.leavesHome(roots[over.root], onto, item)
				then "home"
				else nil
			return { name = "move", args = { from, item.uid, over.root, spot, count }, problem = problem }
		end
	end
	if drop == nil then
		return nil
	end
	local to = if drop.zone then drop.zone.root else (over :: InventoryLayout.Tile).root
	if roots[to] == nil then
		return nil
	end
	-- Try it on a copy.
	local fromCopy = Inventory.copy(roots[from])
	local toCopy = if to == from then fromCopy else Inventory.copy(roots[to])
	local slot = (drop.target :: any).slot
	if slot and count == nil then
		local on = Inventory.holder(toCopy, drop.target.holder)
		local old = on and on.parts and on.parts[slot]
		if old and old.uid ~= item.uid then
			return {
				name = "swap",
				args = { from, item.uid, to, drop.target.holder, slot },
				problem = swap(fromCopy, item, toCopy, drop.target.holder, slot),
				onto = old,
			}
		end
	end
	local problem = Inventory.move(fromCopy, item.uid, toCopy, drop.target, count, never)
	return { name = "move", args = { from, item.uid, to, drop.target, count }, problem = problem }
end

-- Drops `item` (from `from`) where the mouse is. `over` is the tile under it.
function InventoryMoves.drop(
	roots: { [string]: Item },
	from: string,
	item: Item,
	over: InventoryLayout.Tile?,
	where: InventoryLayout.Drop?,
	count: number?
): Ask?
	local ask = drop(roots, from, item, over, where, count)
	if ask then
		ask.item = item
		if over and over.item.uid ~= item.uid then
			ask.onto = ask.onto or over.item
			-- A place on the body that is taken, and none for what is on it.
			if ask.problem == "space" and over.slot then
				ask.problem = "worn"
			end
		end
	end
	return ask
end

-- How many of a stack can go where it is held, for the window that asks.
function InventoryMoves.most(item: Item, over: InventoryLayout.Tile?): number
	local all = Inventory.count(item)
	local onto = over and over.item.uid ~= item.uid and over.item
	local def, other = Items.get(item.id), onto and Items.get(onto.id)
	if onto and other and def then
		local takes: { caliber: string, size: number }? = other.magazine or other.holds
		if takes and def.ammo then
			return math.min(all, takes.size - #(onto.rounds or {}))
		elseif onto.id == item.id then
			return math.min(all, def.stack - Inventory.count(onto))
		end
	end
	return all
end

-- Puts a part of a stack next to it.
function InventoryMoves.split(roots: { [string]: Item }, from: string, item: Item, count: number): Ask?
	local place = roots[from] and Inventory.find(roots[from], item.uid)
	if place == nil or place.slot then
		return nil
	end
	local spot = Inventory.spot(place.holder, { uid = "preview", id = item.id, count = count } :: Item)
	return {
		name = "move",
		args = { from, item.uid, from, spot, count },
		problem = if spot then nil else "space",
		item = item,
	}
end

-- Puts it on, in its place on the body or a magazine into a gun. Nil when it is
-- on already or nothing that is worn.
function InventoryMoves.equip(roots: { [string]: Item }, mine: string, from: string, item: Item): Ask?
	local person, root, def = roots[mine], roots[from], Items.get(item.id)
	local place = root and Inventory.find(root, item.uid)
	if person == nil or place == nil or def == nil or place.slot then
		return nil
	end
	local worn: { [string]: Item } = person.parts or {}
	local first: Ask? = nil
	local function try(holder: Item, slot: string, there: Item?): Ask?
		local target = { holder = holder.uid, slot = slot :: Types.Slot } :: Inventory.Target
		local fromCopy = Inventory.copy(root)
		local toCopy = if from == mine then fromCopy else Inventory.copy(person)
		local ask: Ask = if there
			then {
				name = "swap",
				args = { from, item.uid, mine, holder.uid, slot },
				problem = swap(fromCopy, item, toCopy, holder.uid, slot),
				item = item,
				onto = there,
			}
			else {
				name = "move",
				args = { from, item.uid, mine, target },
				problem = Inventory.move(fromCopy, item.uid, toCopy, target, nil, never),
				item = item,
			}
		if first == nil or first.problem and ask.problem == nil then
			first = ask
		end
		-- A free place before one that is taken.
		return if ask.problem or there then nil else ask
	end
	if def.magazine then
		for _, slot in { "primary", "secondary", "holster" } do
			local gun = worn[slot]
			if gun and table.find(def.magazine.fits, gun.id) then
				local ask = try(gun, "magazine", gun.parts and gun.parts.magazine)
				if ask then
					return ask
				end
			end
		end
		return first
	end
	for _, slot in def.slots do
		if slot ~= "tag" and table.find(PLACES, slot) then
			local ask = try(person, slot, worn[slot])
			if ask then
				return ask
			end
		end
	end
	return first
end

-- Ctrl-click: from me into what I'm searching, or from there to me.
function InventoryMoves.quick(
	roots: { [string]: Item },
	mine: string,
	from: string,
	item: Item,
	other: string?
): Ask?
	local source, root = roots[from], roots[if from ~= mine then mine else other or ""]
	if source == nil or root == nil or root.id == "@ground" then
		return nil
	end
	local problem: string? = Inventory.send(Inventory.copy(source), item.uid, Inventory.copy(root))
	return {
		name = if from ~= mine then "pick" else "send",
		args = { from, item.uid, if from == mine then other else nil },
		problem = if problem == "space" and from ~= mine then "packed" else problem,
		item = item,
	}
end

-- All that is in my backpack into the stash, or nil when there is nothing to do.
function InventoryMoves.empty(roots: { [string]: Item }, mine: string): Ask?
	local me = roots[mine]
	local bag = me and me.parts and me.parts.backpack
	for uid, root in roots do
		if bag and Inventory.home(root) and uid ~= mine and not Inventory.bare(bag) then
			local stayed = Inventory.empty(Inventory.copy(me), bag.uid, Inventory.copy(root))
			return {
				name = "empty",
				args = { mine, bag.uid, uid },
				problem = if stayed > 0 then "rest" else nil,
			}
		end
	end
	return nil
end

export type Choice = {
	label: string,
	ask: Ask,
	key: string?, -- does the same without the menu
	group: number, -- a line stands between two groups
}

-- Nothing goes off in the lobby.
local function atHome(roots: { [string]: Item }): boolean
	for _, root in roots do
		if Inventory.home(root) then
			return true
		end
	end
	return false
end

-- The words that can stand on a case, as a menu of their own.
function InventoryMoves.labels(from: string, item: Item): { Choice }
	local list: { Choice } = {}
	for i, word in Labels.WORDS do
		table.insert(list, {
			label = word,
			ask = { name = "label", args = { from, item.uid, i }, item = item },
			group = 1,
		})
	end
	if item.label then
		table.insert(list, {
			label = "No label",
			ask = { name = "label", args = { from, item.uid, 0 }, item = item },
			group = 2,
		})
	end
	return list
end

-- The right-click menu.
function InventoryMoves.choices(
	roots: { [string]: Item },
	mine: string,
	from: string,
	item: Item,
	hidden: boolean?, -- not examined yet
	away: Ask?, -- what a quick move would do, for something of mine
	wanted: boolean?, -- on your wanted list
	mate: string? -- of the squad, close enough to hand it to
): { Choice }
	local list: { Choice } = {}
	local group = 1
	local function put(label: string, ask: Ask, key: string?)
		ask.item = ask.item or item
		table.insert(list, { label = label, ask = ask, key = key, group = group })
	end
	local function add(label: string, name: string, args: { any }, key: string?)
		put(label, { name = name, args = args }, key)
	end
	local def, root = Items.get(item.id), roots[from]
	if def == nil or root == nil then
		return list
	end
	local home = atHome(roots)
	local function last()
		group = 9
		if from == mine and not home then
			local place = mate and Inventory.find(root, item.uid)
			if place and not (place.slot and table.find(Inventory.KEPT, place.slot :: Types.Slot)) then
				add(`Give to {mate}`, "give", { item.uid })
			end
			add("Drop", "drop", { item.uid }, "Del")
		end
		return list
	end
	if InventoryLayout.searching(item) then
		add("Search", "search", { from, item.uid }, "Click")
	end
	if from ~= mine then
		add("Take", "pick", { from, item.uid }, "Ctrl")
	end
	if hidden then
		add("Examine", "examine", { from, item.uid }, "Double click")
		return last()
	end

	add("Inspect", "inspect", { from, item.uid }, "Double click") -- by the screen
	local place = Inventory.find(root, item.uid)
	-- Worn things show what is in them anyway.
	if def.grids and place and place.grid then
		list[#list].key = "Wheel click"
		add("Open", "open", { from, item.uid }, "Double click") -- the screen does this by itself
	end
	local equip = InventoryMoves.equip(roots, mine, from, item)
	if equip then
		put(
			if equip.name == "swap"
					and equip.onto
					and def.magazine == nil
				then `Swap with {(Items.get(equip.onto.id) :: Types.Def).short}`
				elseif def.magazine then "Put in your gun"
				else "Equip",
			equip,
			"Alt"
		)
	end
	if away then
		put("Put away", away, "Ctrl")
	end

	local all = if from == mine then InventoryMoves.empty(roots, mine) else nil
	if all and all.args[2] == item.uid then
		all.problem = nil -- what fits goes, and the click says so about the rest
		put("All to the stash", all)
	end

	group = 2
	if from == mine and (def.medical or def.food) then
		add("Use", "use", { item.uid })
	end
	if def.pack then
		add("Unpack", "unpack", { from, item.uid })
	end
	local magazine: { caliber: string, size: number }? = def.magazine or def.holds
	if magazine then
		local room = magazine.size - #(item.rounds or {})
		if room > 0 then
			-- The biggest stack of each kind, here or on me or in the stash.
			type Stack = { item: Item, root: string }
			local best: { [string]: Stack } = {}
			for uid, other in roots do
				if uid ~= from and uid ~= mine and string.sub(other.id, 1, 6) ~= "@stash" then
					continue
				end
				Inventory.walk(other, function(inner)
					local ammo = Items.get(inner.id)
					if ammo and ammo.ammo and ammo.ammo.caliber == magazine.caliber then
						local before = best[inner.id]
						if
							before == nil
							or Inventory.count(inner) > Inventory.count(before.item)
							or Inventory.count(inner) == Inventory.count(before.item)
								and uid == from
								and before.root ~= from
						then
							best[inner.id] = { item = inner, root = uid }
						end
					end
					return false
				end)
			end
			local ids: { string } = {}
			for id in best do
				table.insert(ids, id)
			end
			table.sort(ids)
			for _, id in ids do
				local stack = best[id]
				local amount = math.min(room, Inventory.count(stack.item))
				local ammo = Items.get(id) :: Types.Def
				add(
					`Load {ammo.short} ({amount})`,
					"load",
					{ from, item.uid, stack.item.uid, amount, if stack.root == from then nil else stack.root }
				)
			end
		end
		if (from == mine or string.sub(root.id, 1, 6) == "@stash") and #(item.rounds or {}) > 0 then
			add("Unload", "unload", { item.uid, if from == mine then nil else from })
		end
	end
	local fitted = def.gun and item.parts and item.parts.magazine
	if fitted and from == mine then
		add("Take magazine out", "pick", { from, fitted.uid })
	end
	if from == mine and Gunsmith.moddable(item.id) then
		for _, spot in Gunsmith.spots(item) do
			local part = spot.part
			-- What needs a bench comes off on the gun building screen.
			if spot.item and part and part.kind ~= "magazine" and not Gunsmith.bench(part.kind) then
				if Gunsmith.check(item, spot.holder.uid, spot.slot.name) == nil then
					local args = { from, nil :: any, from, spot.holder.uid, spot.slot.name }
					add(`Take off {part.name}`, "fit", args)
				end
			end
		end
	end
	if Inventory.count(item) > 1 and place and place.slot == nil then
		add("Split", "split", { from, item.uid }, "Shift") -- the screen asks how many
	end
	local grenade = def.grenade and Grenades.get(def.grenade)
	if from == mine and grenade and grenade.frag and not home then
		add("Set as tripwire", "tripwire", { item.uid }) -- also by the screen
	end
	if not def.money then
		add(if wanted then "Stop looking for it" else "Look for more", "want", { item.id }) -- by the screen
	end

	group = 3
	if home and (from == mine or string.sub(root.id, 1, 6) == "@stash") then
		-- Only what lies in the stash itself is on their list, not in a case, and what
		-- is carried. The market takes things from the stash alone.
		local lies, carried = false, false
		for _, other in if from == mine then Deals.carried(root) else {} do
			carried = carried or other.uid == item.uid
		end
		for _, placed in if from ~= mine and root.grids then root.grids[1] else {} do
			lies = lies or placed.item.uid == item.uid
		end
		local trader, worth = Traders.best(item)
		if (lies or carried) and trader then
			local pays = Sheet.number(math.max(1, Traders.pays(trader.currency, worth)))
			local money = if trader.currency == "crowns" then "Crowns" else "Marks"
			add(
				`Sell to {string.gsub(trader.name, "^The ", "the ")} ({pays} {money})`,
				"go",
				{ "traders", `sell/{trader.id}/{item.uid}` }
			)
		end
		if lies and Market.refuses(item) == nil then
			add("Sell on the market", "go", { "market", `sell/{item.uid}` })
		end
	end
	if home then
		if Labels.takes(item) then
			add(if item.label then "Change label" else "Label", "labels", { from, item.uid }) -- opens InventoryMoves.labels
		end
		if item.locked or Labels.locks(item) then
			add(if item.locked then "Unlock" else "Lock", "label", { from, item.uid, not item.locked })
		end
		add("Look it up", "go", { "handbook", item.id })
		if def.gun and Gunsmith.moddable(item.id) then
			add("Change parts", "go", { "guns", item.uid })
		end
	end
	return last()
end

return InventoryMoves
