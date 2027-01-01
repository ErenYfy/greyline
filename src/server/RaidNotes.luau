--!strict
-- What only a raid can tell the notes of the test place (TestNotes): who went in
-- with what, who died where to whom, and where somebody stood who pressed the key
-- for "something is wrong here".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Health = require("./Health")
local Map = require(ReplicatedStorage.Shared.Map)
local RaidFlow = require("./RaidFlow")
local RaidLog = require("./RaidLog")
local Story = require(ReplicatedStorage.Shared.Raid.Story)
local TestNotes = require("./TestNotes")
local Town = require(ReplicatedStorage.Shared.Map.Marks)

local RaidNotes = {}

local function minutes(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function spot(at: Vector3): string
	local name = if Town.small() then Town.where(at) else Map.where(at)
	return string.format("%s (%.0f, %.0f, %.0f)", name or "no name", at.X, at.Y, at.Z)
end

local function rootOf(character: Model?): BasePart?
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function died(character: Model, death: Health.Death)
	local player, root = death.player, rootOf(character)
	if player == nil or root == nil then
		return
	end
	local by, from = death.by, rootOf(death.by)
	local killer = ""
	if by and by ~= character then
		-- The notes put "owner" or "friend 1" where a player's name is.
		local kind = by:GetAttribute("Enemy")
		killer = ` by {if type(kind) == "string" then Story.enemy(kind) else by.Name}`
	end
	local far = if from and by ~= character
		then string.format(", %.0f m away", (from.Position - root.Position).Magnitude / Story.METRE)
		else ""
	local how = `{death.cause}{if death.zone then ` in the {death.zone}` else ""}{killer}`
	local weapon = if death.weapon then ` with {death.weapon}` else ""
	TestNotes.add(player, "raid", `killed: {how}{weapon}{far}, at {spot(root.Position)}`)
end

function RaidNotes.start()
	TestNotes.setWhere(function(player)
		local root, left = rootOf(player.Character), RaidFlow.left()
		local time = if left then `{minutes(left)} left` else "before the start"
		return if root then `at {spot(root.Position)}, {time}` else `no body, {time}`
	end)
	RaidLog.onNote(function(player, what, things, names)
		TestNotes.add(player, "raid", `{what}, {things} things: {names}`)
	end)
	Health.onDeath(died)
	RaidFlow.onOut(function(player, result)
		local place = if result.exit then ` by {result.exit}` else ""
		TestNotes.add(
			player,
			"raid",
			`{result.outcome}{place} after {minutes(result.time)}, {result.players} players and {result.enemies} enemies killed, found {result.found} Marks`
		)
	end)
end

return RaidNotes
