--!strict
-- What the Map tab shows (Menu/MapSheet draws it): the chart of this place, the
-- ways out of this raid, and where your quests lead. Never where you are.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charts = require(ReplicatedStorage.Shared.Map.Charts)
local Extracts = require(ReplicatedStorage.Shared.Raid.Extracts)
local HudLayout = require(ReplicatedStorage.Shared.Raid.HudLayout)
local InventoryClient = require("./InventoryClient")
local MapSheet = require(ReplicatedStorage.Shared.Menu.MapSheet)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Night = require(ReplicatedStorage.Shared.Raid.Night)
local Net = require(ReplicatedStorage.Shared.Net)
local Pencil = require(ReplicatedStorage.Shared.Raid.Pencil)
local ProgressClient = require("./ProgressClient")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)

type Exit = { id: string, position: Vector3, open: boolean }

local MapPage = {}

local TOP, FOOT, EDGE = 84, 74, 36 -- free around it, at 1920 x 1080

local exits: { Exit } = {}
local pencil: Pencil.Kind = "cross" -- what the next click draws
local drawn: { Pencil.Sheet } = {} -- yours, and that of the squad
local told: () -> () = function() end

-- The ways out of the raid that is on; none before it.
function MapPage.exits(new: { Exit })
	exits = new
end

function MapPage.chart(): Charts.Chart?
	return Charts.get(workspace:GetAttribute("Chart"))
end

local function ways(chart: Charts.Chart): { MapSheet.Way }
	local list: { MapSheet.Way } = {}
	local person = InventoryClient.person()
	for _, exit in exits do
		local def = Extracts.get(exit.id)
		if def then
			local has = Extracts.ready(def, person)
			local asks = HudLayout.asks(def, has)
			table.insert(list, {
				name = def.name,
				x = exit.position.X,
				z = exit.position.Z,
				open = exit.open,
				lacks = has == false,
				note = if not exit.open then "Closed today" elseif asks ~= "" then asks else "Open",
			})
		end
	end
	if #list == 0 then
		for _, way in chart.ways do
			table.insert(list, { name = way.name, x = way.x, z = way.z, open = true, note = "" })
		end
	end
	return list
end

-- What is still to do here. Handing something in happens at home.
local function quests(chart: Charts.Chart): { MapSheet.Quest }
	local spots: { [string]: Vector3 } = {}
	for _, part in CollectionService:GetTagged("QuestSpot") do
		local id = part:GetAttribute("Id")
		if type(id) == "string" and part:IsA("BasePart") then
			spots[id] = part.Position
		end
	end
	local list: { MapSheet.Quest } = {}
	local progress = ProgressClient.get()
	for _, quest in if progress then Quests.running(progress) else {} do
		local taken = (progress :: Quests.Progress).quests[quest.id]
		for i, task in quest.tasks do
			local count, needed = taken.counts[i] or 0, Quests.needed(task)
			local held = Quests.holds(progress :: Quests.Progress, quest.id, i)
			local placed = not held and (task.kind == "place" or task.kind == "photo" or task.kind == "fetch")
			local at = if not held
					and (task.kind == "place" or task.kind == "photo" or task.kind == "fetch")
				then spots[task.spot]
				else nil
			-- A place of another map stays off this one.
			if count < needed and task.kind ~= "give" and task.kind ~= "build" and (at or not placed) then
				local row: MapSheet.Quest = { text = Quests.words(task), count = `{count}/{needed}` }
				if at then
					row.x = math.clamp(at.X, chart.from.x, chart.to.x)
					row.z = math.clamp(at.Z, chart.from.z, chart.to.z)
				end
				table.insert(list, row)
			end
		end
	end
	-- What has a number on the map first.
	table.sort(list, function(a: MapSheet.Quest, b: MapSheet.Quest): boolean
		if (a.x ~= nil) ~= (b.x ~= nil) then
			return a.x ~= nil
		end
		return a.text < b.text
	end)
	return list
end

-- The map was opened: what the others drew meanwhile.
function MapPage.look()
	Net.event("MapPencil"):FireServer()
end

-- A click on the map or on what stands beside it. Returns whether it was one.
function MapPage.press(action: { name: string, arg: any }, x: number, y: number): boolean
	if action.name == "pencil" then
		pencil = action.arg
	elseif action.name == "draw" then
		local px, pz, reach = MapSheet.place(x, y)
		if px == nil then
			return true
		end
		local mine = if drawn[1] then drawn[1].marks else {}
		local old = Pencil.near(mine, px, pz, reach)
		if old then
			Net.event("MapPencil"):FireServer(old.x, old.z)
		else
			Net.event("MapPencil"):FireServer(px, pz, pencil)
		end
	else
		return false
	end
	return true
end

-- `changed` is called when somebody drew something.
function MapPage.start(changed: () -> ())
	told = changed
	Net.event("MapPencil").OnClientEvent:Connect(function(new: { Pencil.Sheet })
		for _, sheet in new do
			local player = Players:GetPlayerByUserId(sheet.who)
			sheet.name = if player and player ~= Players.LocalPlayer then Names.of(player) else nil
		end
		drawn = new
		told()
	end)
end

function MapPage.input(chart: Charts.Chart, width: number, height: number, s: number): MapSheet.Input
	return {
		x = EDGE * s,
		y = TOP * s,
		w = width - EDGE * 2 * s,
		h = height - (TOP + FOOT) * s,
		s = s,
		chart = chart,
		ways = ways(chart),
		quests = quests(chart),
		pencil = pencil,
		drawn = drawn,
		night = Night.depth(Lighting.ClockTime),
	}
end

return MapPage
