--!strict
-- Hands out models. The library is far bigger than any player needs, and all
-- that is in ReplicatedStorage is sent to everyone before they can play. So it
-- stays in ServerStorage, and what somebody asks for is moved over.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Models = require(ReplicatedStorage.Shared.Models)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)

local Shelf = {}

local MOST = 40 -- models in one message; server/Guard allows no more
local LONGEST = 80 -- letters in a name

local limit = RateLimiter.new(8, 40)
local out: Folder

-- Whether everyone has it now, or soon.
local function move(name: string): boolean
	local shelf, id = string.match(name, "^(%a+)/([%w_]+)$")
	if shelf == nil or id == nil then
		return false
	end
	local place = out:FindFirstChild(shelf)
	if place and place:FindFirstChild(id) then
		return true
	end
	local library = ServerStorage:FindFirstChild("Assets")
	local models = library and library:FindFirstChild(shelf)
	local model = models and models:FindFirstChild(id)
	if model == nil then
		return false
	end
	if place == nil then
		place = Instance.new("Folder");
		(place :: Instance).Name = shelf;
		(place :: Instance).Parent = out
	end
	model:SetAttribute(Models.COUNT, #model:GetDescendants())
	model.Parent = place
	return true
end

-- `first`: what every player needs right away, like "Props/grass_a".
function Shelf.start(first: { string })
	out = Instance.new("Folder")
	out.Name = "Assets"
	local library = ServerStorage:FindFirstChild("Assets")
	out:SetAttribute(Models.SLEEVES, library ~= nil and library:FindFirstChild("Sleeves") ~= nil)
	for _, name in first do
		move(name)
	end
	out.Parent = ReplicatedStorage
	Net.event("Models").OnServerEvent:Connect(function(player, names: unknown)
		if type(names) ~= "table" or not limit:allow(player, os.clock()) then
			return
		end
		local missing = {}
		for i = 1, MOST do
			local name = (names :: { unknown })[i]
			if type(name) ~= "string" or #name > LONGEST then
				break
			end
			if not move(name) then
				table.insert(missing, name)
			end
		end
		if #missing > 0 then
			Net.event("Models"):FireClient(player, missing)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return Shelf
