--!strict
-- The insurance page of the lobby. Economy/InsuranceLayout decides what it
-- looks like.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InsuranceLayout = require(ReplicatedStorage.Shared.Economy.InsuranceLayout)
local InventoryClient = require("./InventoryClient")
local Net = require(ReplicatedStorage.Shared.Net)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local ProgressClient = require("./ProgressClient")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local InsuranceScreen = {}

local parcels: { Parcels.Parcel } = {}

-- How many parcels can be collected now.
function InsuranceScreen.waiting(): number
	local now, count = workspace:GetServerTimeNow(), 0
	for _, parcel in parcels do
		count += if now >= parcel.at and now < parcel.till then 1 else 0
	end
	return count
end

function InsuranceScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet
	return InsuranceLayout.solve({
		width = width,
		height = height,
		notes = notes,
		unix = math.floor(workspace:GetServerTimeNow()),
		me = Players.LocalPlayer.UserId,
		person = InventoryClient.person(),
		stash = InventoryClient.stash(),
		parcels = parcels,
		news = ProgressClient.news(),
	})
end

function InsuranceScreen.soldier(): Set.Shot?
	return Set.BESIDE
end

function InsuranceScreen.click(action: Sheet.Action)
	Net.event("InsuranceAsk"):FireServer(action.name, action.arg)
end

function InsuranceScreen.start()
	Net.event("ParcelState").OnClientEvent:Connect(function(new: { Parcels.Parcel })
		parcels = new
	end)
end

return InsuranceScreen
