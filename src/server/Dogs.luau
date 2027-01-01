--!strict
-- Looks who moves through the town and lets a dog bark near one of them
-- (shared/Dogs). Everybody hears the same dog in the same place.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage.Shared.Dogs)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local Weather = require("./Weather")

local Dogs = {}

local HEARD = 420 -- studs
local TRIES = 6
local JUMPED = 120 -- studs in one look: put somewhere, not walked there

local random = Random.new()
local last: { [Model]: Vector3 } = {}

local function movers(): { Data.Mover }
	local list: { Data.Mover } = {}
	local now: { [Model]: Vector3 } = {}
	local function add(body: Instance?)
		local root = body and body:FindFirstChild("HumanoidRootPart")
		if body == nil or not body:IsA("Model") or root == nil or not root:IsA("BasePart") then
			return
		end
		local moved = if last[body] then (root.Position - last[body]).Magnitude else 0
		now[body] = root.Position
		table.insert(list, { at = root.Position, moved = if moved > JUMPED then 0 else moved })
	end
	for _, player in Players:GetPlayers() do
		add(player.Character)
	end
	for _, body in CollectionService:GetTagged("Soldier") do
		if body:GetAttribute("Enemy") then
			add(body)
		end
	end
	last = now
	return list
end

local function bark(): boolean
	local all = movers()
	local rain = workspace:GetAttribute("Rain")
	local mover = Data.woken(all, if type(rain) == "number" then rain else 0, random:NextNumber())
	if mover == nil then
		return false
	end
	for _ = 1, TRIES do
		local at = Data.place(mover, all, random:NextNumber(), random:NextNumber())
		if at then
			for _, player in Near.players(at, HEARD) do
				Net.event("Dog"):FireClient(player, at)
			end
			return true
		end
	end
	return false
end

-- Only the mining town has them.
function Dogs.start()
	if workspace:GetAttribute("Mist") ~= true then
		return
	end
	task.spawn(function()
		local quiet = Data.pause(random:NextNumber(), Weather.night())
		while true do
			task.wait(Data.LOOK)
			quiet -= Data.LOOK
			if quiet > 0 then
				movers() -- so the next look knows who moved
			elseif bark() then
				quiet = Data.pause(random:NextNumber(), Weather.night())
			end
		end
	end)
end

return Dogs
