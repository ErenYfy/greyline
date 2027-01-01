--!strict
-- The ways out of Halvard, what each one asks for, and whether it lets you go.
-- Pure: the server runs it for real, the client uses it to know what to show.
local Inventory = require("../Inventory")
local Train = require("./Train")
local Types = require("../Items/Types")

type Item = Types.Item

export type Def = {
	id: string, -- the Id attribute on the map's Extract parts
	name: string,
	part: string?, -- of the map, see Map/Here; the old town when left out
	stay: number, -- seconds to stand there
	chance: number?, -- open in this share of the raids; always when left out
	key: string?, -- item that opens it, for everybody, for the rest of the raid
	pay: number?, -- Marks, each player for themselves
	together: boolean?, -- needs everyone of the squad who is still alive, two at least
	call: { item: string, arrives: number, waits: number }?, -- a pickup that has to be called
	train: boolean?, -- whoever is on board when it leaves is out (Raid/Train); `stay` doesn't count
}

export type Exit = {
	def: Def,
	open: boolean, -- false: not in this raid
	unlocked: boolean,
	paid: { [number]: boolean }, -- by user id
	calledAt: number?,
	plan: Train.Plan?, -- of a train that comes in this raid
}

export type Status =
	"open"
	| "closed" -- not in this raid
	| "key"
	| "pay"
	| "call"
	| "squad" -- not everyone is here, or there is nobody else
	| "coming" -- the pickup is on its way
	| "away" -- a train that isn't there: nobody is told anything

local Extracts = {}

local list: { Def } = {
	{ id = "rail_tunnel", name = "Rail Tunnel", stay = 7 },
	{ id = "logging_road", name = "Logging Road", stay = 7 },
	{ id = "canal_barge", name = "Canal Barge", stay = 10, chance = 0.5 },
	{ id = "freight_gate", name = "Freight Gate", part = "station", stay = 7, key = "key_freight_gate" },
	{ id = "canal_weir", name = "Canal Weir", stay = 8, together = true },
	{ id = "south_checkpoint", name = "South Checkpoint", stay = 7, pay = 3000 },
	{
		id = "radio_mast",
		name = "Radio Mast",
		stay = 5,
		call = { item = "field_radio", arrives = 60, waits = 45 },
	},
	{ id = "bus_stop", name = "Bus Stop", part = "station_street", stay = 7 },
	{ id = "west_line", name = "Cut Fence", part = "station", stay = 7 },
	{ id = "smugglers_tunnel", name = "Smuggler's Tunnel", part = "station", stay = 7 },
	{ id = "army_train", name = "Army Train", part = "station", stay = 0, train = true },
	{ id = "roadblock", name = "Roadblock", part = "station", stay = 7, pay = 3000 },
}
Extracts.list = list

function Extracts.get(id: string): Def?
	for _, def in list do
		if def.id == id then
			return def
		end
	end
	return nil
end

-- A fresh one for each raid, which began at `startedAt`.
function Extracts.new(def: Def, random: () -> number, startedAt: number?): Exit
	return {
		def = def,
		open = def.chance == nil or random() < def.chance,
		unlocked = false,
		paid = {},
		calledAt = nil,
		plan = if def.train then Train.plan(startedAt or 0, random) else nil,
	}
end

-- What it says to this player now. The number is when that changes: when the
-- pickup arrives, or when it leaves again. `here` and `alive` count their squad.
function Extracts.status(
	exit: Exit,
	who: number,
	now: number,
	here: number?,
	alive: number?
): (Status, number?)
	local def = exit.def
	if def.train then
		return if exit.plan and Train.stands(exit.plan, now) then "open" else "away", nil
	elseif not exit.open then
		return "closed", nil
	elseif def.key and not exit.unlocked then
		return "key", nil
	elseif def.pay and not exit.paid[who] then
		return "pay", nil
	elseif def.together and ((alive or 1) < 2 or (here or 1) < (alive or 1)) then
		return "squad", nil
	elseif def.call then
		local arrives = exit.calledAt and exit.calledAt + def.call.arrives
		if arrives == nil or now >= arrives + def.call.waits then
			return "call", nil
		elseif now < arrives then
			return "coming", arrives
		end
		return "open", arrives + def.call.waits
	end
	return "open", nil
end

function Extracts.money(person: Item): number
	local total = 0
	Inventory.walk(person, function(item)
		if item.id == "marks" then
			total += Inventory.count(item)
		end
		return false
	end)
	return total
end

-- Whether this person carries what it takes.
function Extracts.has(def: Def, person: Item): boolean
	if def.key then
		return Inventory.first(person, def.key) ~= nil
	elseif def.pay then
		return Extracts.money(person) >= def.pay
	elseif def.call then
		return Inventory.first(person, def.call.item) ~= nil
	end
	return false
end

-- Whether what it asks for is with them. Nil when it asks for nothing one can carry.
function Extracts.ready(def: Def, person: Item?): boolean?
	if not (def.key or def.pay or def.call) then
		return nil
	end
	return person ~= nil and Extracts.has(def, person)
end

local function pay(person: Item, amount: number)
	local stacks: { Item } = {}
	Inventory.walk(person, function(item)
		if item.id == "marks" then
			table.insert(stacks, item)
		end
		return false
	end)
	for _, stack in stacks do
		local part = math.min(amount, Inventory.count(stack))
		amount -= part
		if part == Inventory.count(stack) then
			Inventory.remove(person, stack.uid)
		else
			stack.count = Inventory.count(stack) - part
		end
		if amount <= 0 then
			return
		end
	end
end

-- Opens the gate, pays the guard or calls the pickup. Takes nothing and returns
-- false when it isn't needed now or the person doesn't have it.
function Extracts.use(exit: Exit, who: number, person: Item, now: number): boolean
	local def = exit.def
	local status = Extracts.status(exit, who, now)
	if not Extracts.has(def, person) then
		return false
	elseif status == "key" then
		Inventory.useUp(person, Inventory.first(person, def.key :: string) :: Item)
		exit.unlocked = true
	elseif status == "pay" then
		pay(person, def.pay :: number)
		exit.paid[who] = true
	elseif status == "call" then
		Inventory.useUp(person, Inventory.first(person, (def.call :: any).item) :: Item)
		exit.calledAt = now
	else
		return false
	end
	return true
end

-- Whether a point is in a box that may be turned.
function Extracts.inside(at: CFrame, size: Vector3, point: Vector3): boolean
	local p = at:PointToObjectSpace(point)
	return math.abs(p.X) <= size.X / 2 and math.abs(p.Y) <= size.Y / 2 and math.abs(p.Z) <= size.Z / 2
end

return Extracts
