--!strict
-- The insurance page of the lobby. Economy/InsuranceLayout decides what it
-- looks like.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Insurance = require(ReplicatedStorage.Shared.Economy.Insurance)
local InsuranceLayout = require(ReplicatedStorage.Shared.Economy.InsuranceLayout)
local InventoryClient = require("./InventoryClient")
local Net = require(ReplicatedStorage.Shared.Net)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local ProgressClient = require("./ProgressClient")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local InsuranceScreen = {}

local parcels: { Parcels.Parcel } = {}
local off: { [string]: boolean } = {} -- everything is ticked until they say otherwise
local page = 1

-- How many parcels can be collected now.
function InsuranceScreen.waiting(): number
	local now, count = workspace:GetServerTimeNow(), 0
	for _, parcel in parcels do
		count += if now >= parcel.at and now < parcel.till then 1 else 0
	end
	return count
end

-- How many things drifters brought that nobody took yet.
function InsuranceScreen.brought(): number
	local now, count = workspace:GetServerTimeNow(), 0
	for _, parcel in parcels do
		count += if parcel.from == "drifter" and now < parcel.till then #parcel.items else 0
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
		off = off,
		page = page,
		news = ProgressClient.news(),
	})
end

function InsuranceScreen.soldier(): Set.Shot?
	return Set.INSURED
end

function InsuranceScreen.click(action: Sheet.Action)
	local name, arg = action.name, action.arg
	if name == "tick" then
		off[arg] = not off[arg] or nil
	elseif name == "tickAll" then
		table.clear(off)
		local person = InventoryClient.person()
		for _, row in if arg or person == nil then {} else Insurance.rows(person, Players.LocalPlayer.UserId) do
			off[row.id] = true
		end
	elseif name == "page" then
		page = arg
	else
		Net.event("InsuranceAsk"):FireServer(name, arg)
	end
end

function InsuranceScreen.start()
	Net.event("ParcelState").OnClientEvent:Connect(function(new: { Parcels.Parcel })
		parcels = new
	end)
end

return InsuranceScreen
