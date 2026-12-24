--!strict
-- The hideout page of the lobby. Hideout/HideoutLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hideout = require(ReplicatedStorage.Shared.Hideout)
local HideoutLayout = require(ReplicatedStorage.Shared.Hideout.HideoutLayout)
local InventoryClient = require("./InventoryClient")
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local HideoutScreen = {}

local state: Hideout.State? = nil
local room = Hideout.list[1].id

-- The state as it is now.
local function current(): Hideout.State?
	return if state then Hideout.at(state, workspace:GetServerTimeNow()) else nil
end

-- How many rooms have something ready.
function HideoutScreen.waiting(): number
	local now, count = current(), 0
	if now then
		for _, each in Hideout.list do
			count += if Hideout.ready(now, each.id, workspace:GetServerTimeNow()) then 1 else 0
		end
	end
	return count
end

function HideoutScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet
	return HideoutLayout.solve({
		width = width,
		height = height,
		notes = notes,
		now = workspace:GetServerTimeNow(),
		state = current(),
		stash = InventoryClient.stash(),
		room = room,
		news = ProgressClient.news(),
	})
end

function HideoutScreen.click(action: Sheet.Action)
	if action.name == "room" then
		room = action.arg
	else
		Net.event("HideoutAsk"):FireServer(action.name, action.arg)
	end
end

function HideoutScreen.start()
	Net.event("HideoutState").OnClientEvent:Connect(function(new: Hideout.State)
		state = new
	end)
end

return HideoutScreen
