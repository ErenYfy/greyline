--!strict
-- One line in the server's log for everybody who goes into a raid, gets out or dies, with all they carry.
-- When somebody says "my gun is gone", these lines tell what really happened. The game's owner reads them
-- in the game itself: F9, Log, Server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)

local RaidLog = {}

local listeners: { (player: Player, what: string, things: number, names: string) -> () } = {}

-- Studio cuts a line at 1,024 letters.
local LONGEST = 900

-- "bandage x3, rifle(14)", in the order of the alphabet, so two lines can be laid side by side. What is
-- fitted on a gun is only counted, or two rifles would fill the line.
function RaidLog.list(person: Items.Item): (number, string)
	local many: { [string]: number }, things = {}, 0
	local function add(item: Items.Item)
		local def, fitted = Items.get(item.id), 0
		if def and def.gun then
			Inventory.walk(item, function()
				fitted += 1
				return nil
			end)
		end
		local name = if fitted > 1 then `{item.id}({fitted - 1})` else item.id
		many[name] = (many[name] or 0) + Inventory.count(item)
		things += 1
	end
	local function inside(item: Items.Item)
		local def = Items.get(item.id)
		if def and def.gun then
			return
		end
		for _, part in item.parts or {} do
			add(part)
			inside(part)
		end
		for _, grid in item.grids or {} do
			for _, placed in grid do
				add(placed.item)
				inside(placed.item)
			end
		end
	end
	inside(person)
	local names = {}
	for name, count in many do
		table.insert(names, if count > 1 then `{name} x{count}` else name)
	end
	table.sort(names)
	return things, table.concat(names, ", ")
end

-- Called with every line, in parts. The test place's notes listen.
function RaidLog.onNote(listener: (player: Player, what: string, things: number, names: string) -> ())
	table.insert(listeners, listener)
end

function RaidLog.note(player: Player, what: string, person: Items.Item?)
	local things, names = 0, ""
	if person then
		things, names = RaidLog.list(person)
	end
	for _, listener in listeners do
		task.spawn(listener, player, what, things, names)
	end
	local line =
		`[Raid] {os.date("!%H:%M:%S", os.time())} UTC, {player.UserId} {what}, {things} things: {names}`
	print(if #line > LONGEST then `{string.sub(line, 1, LONGEST)} ...` else line)
end

return RaidLog
