--!strict
-- The question in the lobby after a lost connection (Raid/ReturnLayout): go back
-- to the soldier who still stands in the raid, or give them up.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grounds = require(ReplicatedStorage.Shared.Raid.Grounds)
local Net = require(ReplicatedStorage.Shared.Net)
local ReturnLayout = require(ReplicatedStorage.Shared.Raid.ReturnLayout)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local Zoom = require(ReplicatedStorage.Shared.Menu.Zoom)

local Returning = {}

local till: number? = nil -- Unix time
local sure, going = false, false

-- True while it has to be answered. Nothing else can be opened.
function Returning.asked(): boolean
	return till ~= nil
end

-- On the way back to them.
function Returning.going(): boolean
	return going
end

function Returning.solve(width: number, height: number): Sheet.Sheet
	return ReturnLayout.solve({
		width = width,
		height = height,
		scale = Zoom.scale(width, height),
		left = (till or 0) - workspace:GetServerTimeNow(),
		sure = sure,
		going = going,
		place = (Grounds.get(Grounds.NOW) :: Grounds.Ground).name,
	})
end

function Returning.press(action: Sheet.Action)
	if action.name ~= "return" or going then
		return
	elseif action.arg == true then
		going = true
		Net.event("RaidReturn"):FireServer(true)
	elseif sure then
		Net.event("RaidReturn"):FireServer(false)
	else
		sure = true
	end
end

function Returning.start()
	Net.event("RaidReturn").OnClientEvent:Connect(function(new: number?)
		till, sure, going = new, false, false
	end)
end

return Returning
