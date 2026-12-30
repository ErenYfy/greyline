--!strict
-- Turns what the player does with the mouse into one request to the server,
-- and says beforehand whether it will work.
local Gunsmith = require("../Gunsmith")
local Grenades = require("../Grenades")
local Inventory = require("../Inventory")
local InventoryLayout = require("./InventoryLayout")
local Items = require("../Items")
local Types = require("../Items/Types")

type Item = Types.Item

export type Ask = { name: string, args: { any }, problem: Inventory.Problem? }

local InventoryMoves = {}

local function never(): string
	return "preview"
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

-- Drops `item` (from `from`) where the mouse is. `over` is the tile under it.
function InventoryMoves.drop(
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
		if takes and def.ammo and from == over.root then
			local room = takes.size - #(onto.rounds or {})
			local amount = math.min(count or Inventory.count(item), room)
			local problem: Inventory.Problem? = if takes.caliber ~= def.ammo.caliber
				then "caliber"
				elseif amount < 1 then "full"
				else nil
			return { name = "load", args = { from, onto.uid, item.uid, amount }, problem = problem }
		end
		if ontoDef and ontoDef.gun and ontoDef.holds == nil and def.magazine then
			drop = {
				zone = nil :: any,
				target = { holder = onto.uid, slot = "magazine" :: Types.Slot } :: Inventory.Target,
			}
		elseif ontoDef and ontoDef.gun and def.part and Gunsmith.moddable(onto.id) then
			return InventoryMoves.fit(from, item, over.root, onto)
		elseif onto.id == item.id and def.stack > 1 then
			return {
				name = "merge",
				args = { from, item.uid, over.root, onto.uid, count },
				problem = if Inventory.count(onto) >= def.stack then "full" else nil,
			}
		elseif ontoDef and ontoDef.grids then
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
	local problem = Inventory.move(fromCopy, item.uid, toCopy, drop.target, count, never)
	return { name = "move", args = { from, item.uid, to, drop.target, count }, problem = problem }
end

-- Ctrl-click: from me into what I'm searching, or from there to me.
function InventoryMoves.quick(
	roots: { [string]: Item },
	mine: string,
	from: string,
	item: Item,
	other: string?
): Ask?
	if from ~= mine then
		local spot = roots[mine] and Inventory.quickSpot(roots[mine], item)
		return { name = "pick", args = { from, item.uid }, problem = if spot then nil else "space" }
	end
	local root = other and roots[other]
	if root == nil or root.id == "@ground" then
		return nil
	end
	local spot = Inventory.spot(root, item)
	return {
		name = "move",
		args = { from, item.uid, other, spot },
		problem = if spot then nil else "space",
	}
end

export type Choice = { label: string, ask: Ask }

-- Nothing goes off in the lobby.
local function atHome(roots: { [string]: Item }): boolean
	for _, root in roots do
		if string.sub(root.id, 1, 6) == "@stash" then
			return true
		end
	end
	return false
end

-- The right-click menu.
function InventoryMoves.choices(
	roots: { [string]: Item },
	mine: string,
	from: string,
	item: Item,
	hidden: boolean?, -- not examined yet
	wanted: boolean? -- on your wanted list
): { Choice }
	local list: { Choice } = {}
	local function add(label: string, name: string, args: { any })
		table.insert(list, { label = label, ask = { name = name, args = args, problem = nil } })
	end
	local def, root = Items.get(item.id), roots[from]
	if def == nil or root == nil then
		return list
	end
	if from ~= mine then
		add("Take", "pick", { from, item.uid })
	end
	-- Worn things show what is in them anyway.
	local lies = Inventory.find(root, item.uid)
	if not hidden and def.grids and lies and lies.grid then
		add("Open", "open", { from, item.uid }) -- the screen does this by itself
	end
	if hidden then
		add("Examine", "examine", { from, item.uid })
		if from == mine then
			add("Drop", "drop", { item.uid })
		end
		return list
	end
	if def.pack then
		add("Unpack", "unpack", { from, item.uid })
	end
	if from == mine and (def.medical or def.food) then
		add("Use", "use", { item.uid })
	end
	local magazine: { caliber: string, size: number }? = def.magazine or def.holds
	if magazine then
		local room = magazine.size - #(item.rounds or {})
		if room > 0 then
			-- The biggest stack of each kind that is in the same place.
			local best: { [string]: Item } = {}
			Inventory.walk(root, function(inner)
				local ammo = Items.get(inner.id)
				if ammo and ammo.ammo and ammo.ammo.caliber == magazine.caliber then
					if best[inner.id] == nil or Inventory.count(inner) > Inventory.count(best[inner.id]) then
						best[inner.id] = inner
					end
				end
				return false
			end)
			local ids: { string } = {}
			for id in best do
				table.insert(ids, id)
			end
			table.sort(ids)
			for _, id in ids do
				local stack = best[id]
				local amount = math.min(room, Inventory.count(stack))
				local ammo = Items.get(id) :: Types.Def
				add(`Load {ammo.short} ({amount})`, "load", { from, item.uid, stack.uid, amount })
			end
		end
		if from == mine and #(item.rounds or {}) > 0 then
			add("Unload", "unload", { item.uid })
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
	if Inventory.count(item) > 1 then
		local place = Inventory.find(root, item.uid)
		local half = Inventory.count(item) // 2
		if place and place.slot == nil then
			local part: Item = { uid = "preview", id = item.id, count = half }
			local spot = Inventory.spot(place.holder, part)
			if spot then
				add(`Split ({half})`, "move", { from, item.uid, from, spot, half })
			end
		end
	end
	local grenade = def.grenade and Grenades.get(def.grenade)
	if from == mine and grenade and grenade.frag and not atHome(roots) then
		add("Set as tripwire", "tripwire", { item.uid }) -- also by the screen
	end
	if not def.money then
		add(if wanted then "Stop looking for it" else "Look for more", "want", { item.id }) -- by the screen
	end
	add("Details", "details", { from, item.uid }) -- by the screen as well
	if from == mine then
		add("Drop", "drop", { item.uid })
	end
	return list
end

return InventoryMoves
