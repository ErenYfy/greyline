--!strict
-- The town's main switch. Whoever throws it gives the dead lamps their light
-- back for the rest of the raid and opens the electric locks, and every enemy
-- far around hears it. Map/Marks says where the switch and those doors are.
--
-- The switch is a part tagged MainsSwitch; `On` is the server time it was thrown.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ai = require("./Ai")
local Doors = require("./Doors")
local Health = require("./Health")
local Net = require(ReplicatedStorage.Shared.Net)
local Progress = require("./Progress")
local RaidFlow = require("./RaidFlow")
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Rules = require(ReplicatedStorage.Shared.Raid.Mains)
local Sight = require(ReplicatedStorage.Shared.Sight)
local TownLamps = require("./TownLamps")

local Mains = {}

local WORDS = "Somebody has switched the town's power on"
-- Only for who did it: the others have to know what it opens.
local YOURS = "The town has power. The electric lock in the Post Office opens"

local random = Random.new()
local limit = RateLimiter.new(2, 3)
local switch: BasePart? = nil
local locks: { Model } = {}
local round = 0 -- what was still to come on belongs to an older one

local function off()
	round += 1
	if switch then
		switch:SetAttribute("On", nil)
	end
	TownLamps.dead()
	for _, door in locks do
		Doors.power(door, false)
	end
end

local function throw(at: Vector3, by: Player)
	local mine = round
	local function later(place: Vector3, run: () -> ())
		task.delay(Rules.after((place - at).Magnitude, random:NextNumber()), function()
			if round == mine then
				run()
			end
		end)
	end
	Ai.hear(at, Rules.LOUD, nil) -- they come for the noise, not for a face
	for _, player in Players:GetPlayers() do
		Progress.say(player, if player == by then YOURS else WORDS)
	end
	TownLamps.feed(later)
	for _, door in locks do
		local place = (door:GetAttribute("Hinge") :: CFrame).Position
		later(place, function()
			Doors.power(door, true)
			Ai.hear(place, Rules.BELL, nil)
		end)
	end
end

local function onThrow(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local lever = switch
	if lever == nil or character == nil or root == nil or not limit:allow(player, os.clock()) then
		return
	elseif lever:GetAttribute("On") or RaidFlow.left() == nil or not Health.alive(character) then
		return
	elseif
		(root.Position - lever.Position).Magnitude > Rules.REACH
		or not Sight.reaches(root.Position, lever.Position)
	then
		return
	end
	lever:SetAttribute("On", workspace:GetServerTimeNow())
	throw(lever.Position, player)
end

-- After the doors and Marks.lay (RaidFlow.start).
function Mains.start()
	for _, mark in CollectionService:GetTagged("MainsSwitch") do
		switch = mark :: BasePart
	end
	for _, mark in CollectionService:GetTagged("MainsDoor") do
		local door = Doors.wire((mark :: BasePart).Position)
		if door then
			table.insert(locks, door)
		end
	end
	off()
	RaidFlow.onStart(off)
	Net.event("MainsThrow").OnServerEvent:Connect(onThrow)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return Mains
