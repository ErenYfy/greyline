--!strict
-- Keeps what somebody drew on their map (Raid/Pencil), and shows it to their squad and
-- nobody else.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Charts = require(ReplicatedStorage.Shared.Map.Charts)
local Net = require(ReplicatedStorage.Shared.Net)
local Pencil = require(ReplicatedStorage.Shared.Raid.Pencil)
local RaidFlow = require("./RaidFlow")
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require("./Saves")
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local Pencils = {}

local limiter = RateLimiter.new(4, 8)

local function of(player: Player, place: string): { Pencil.Mark }
	local data = Saves.data(player)
	return if data then data.drawn[place] or {} else {}
end

local function tell(player: Player, place: string)
	local list: { Pencil.Sheet } = { { who = player.UserId, marks = of(player, place) } }
	for _, other in Players:GetPlayers() do
		if other ~= player and RaidFlow.sameSquad(player, other) then
			local marks = of(other, place)
			if #marks > 0 then
				table.insert(list, { who = other.UserId, marks = marks })
			end
		end
	end
	Net.event("MapPencil"):FireClient(player, list)
end

-- Without a place they only want to see; without a kind it is rubbed out.
local function onDraw(player: Player, x: unknown, z: unknown, kind: unknown)
	local place = workspace:GetAttribute("Chart") :: string
	local chart = Charts.get(place)
	local data = Saves.data(player)
	if chart == nil or data == nil or not limiter:allow(player, os.clock()) then
		return
	end
	if x == nil then
		tell(player, place)
		return
	elseif
		not Validate.number(x, chart.from.x, chart.to.x)
		or not Validate.number(z, chart.from.z, chart.to.z)
		or not (kind == nil or Pencil.known(kind))
	then
		return
	end
	local marks = data.drawn[place] or {}
	if kind == nil then
		Pencil.rub(marks, x :: number, z :: number)
	else
		Pencil.draw(marks, x :: number, z :: number, kind :: Pencil.Kind)
	end
	data.drawn[place] = if #marks > 0 then marks else nil
	tell(player, place)
	for _, other in Players:GetPlayers() do
		if other ~= player and RaidFlow.sameSquad(player, other) then
			tell(other, place)
		end
	end
end

function Pencils.start()
	Net.event("MapPencil").OnServerEvent:Connect(onDraw)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return Pencils
