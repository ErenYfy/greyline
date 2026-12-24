--!strict
-- Gives enemies and players a voice. Enemies' lines follow from what the server
-- shows of them anyway; what players call out comes from server/Callouts.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MenuSounds = require("./MenuSounds")
local Net = require(ReplicatedStorage.Shared.Net)
local Rules = require(ReplicatedStorage.Shared.Voices)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Voices = {}

local CRY = 130 -- studs
local NEAR = 5 -- studs between a blow and the one it landed on
local LOUD, SOFT = 0.9, 0.5
local OWN = 0.45 -- your own cries, inside your own head

type Speaker = { character: Model, voice: string, enemy: boolean, stop: (() -> ())? }

local speakers: { [Model]: Speaker } = {}
local said: { Rules.Said } = {}

local function headOf(character: Model): BasePart?
	return (character:FindFirstChild("Head") or character:FindFirstChild("UpperTorso")) :: BasePart?
end

local function say(s: Speaker, line: string, volume: number, range: number, always: boolean?)
	local head = headOf(s.character)
	if head == nil then
		return
	end
	local now = os.clock()
	if not always and not Rules.cry(line) and not Rules.may(said, s, head.Position, now) then
		return
	end
	table.insert(said, { at = now, by = s, position = head.Position })
	if s.stop then
		s.stop() -- nobody says two things at once
	end
	s.stop = Sfx.at(Sounds.takes(`voices/{s.voice}/{line}`), head.Position, volume, range)
end

local function enemy(s: Speaker)
	local model = s.character
	local doing = model:GetAttribute("Doing") :: string?
	model:GetAttributeChangedSignal("Doing"):Connect(function()
		local before = doing
		doing = model:GetAttribute("Doing") :: string?
		local line, chance = Rules.react(before, doing)
		if line and speakers[model] == s and math.random() < chance then
			say(s, line, LOUD, Rules.SHOUT)
		end
	end)
	model:GetAttributeChangedSignal("Voice"):Connect(function()
		local shout = model:GetAttribute("Voice")
		local line = if type(shout) == "string" then Rules.SHOUTS[string.split(shout, " ")[1]] else nil
		if line and speakers[model] == s then
			say(s, line, LOUD, Rules.SHOUT)
		end
	end)
	model:GetAttributeChangedSignal("Reloading"):Connect(function()
		if model:GetAttribute("Reloading") and speakers[model] == s and math.random() < 0.5 then
			say(s, "reload", LOUD, Rules.SHOUT)
		end
	end)
	model:GetAttributeChangedSignal("Act"):Connect(function()
		local act = model:GetAttribute("Act")
		if type(act) == "string" and string.sub(act, 1, 5) == "pull " and math.random() < 0.8 then
			say(s, "throw", LOUD, Rules.SHOUT)
		end
	end)
end

local function volumeOf(s: Speaker): number
	return if s.character == Players.LocalPlayer.Character then OWN else LOUD
end

local function add(character: Model, voice: string, isEnemy: boolean)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid == nil or speakers[character] or humanoid.Health <= 0 then
		return
	end
	local s: Speaker = { character = character, voice = voice, enemy = isEnemy, stop = nil }
	speakers[character] = s
	humanoid.Died:Once(function()
		say(s, "death", volumeOf(s), CRY)
		speakers[character] = nil
	end)
	character.Destroying:Once(function()
		speakers[character] = nil
	end)
	if isEnemy then
		enemy(s)
	end
end

local function hurt(position: Vector3)
	local best: Speaker?, near = nil, NEAR
	for _, s in speakers do
		local head = headOf(s.character)
		local away = if head then (head.Position - position).Magnitude else math.huge
		if away < near then
			best, near = s, away
		end
	end
	if best then
		local line = if best.enemy and math.random() < 0.25 then "hit" else "pain"
		say(best, line, volumeOf(best), CRY)
	end
end

function Voices.start()
	local function join(player: Player)
		local voice = Rules.player(player.UserId)
		player.CharacterAdded:Connect(function(character)
			add(character, voice, false)
		end)
		if player.Character then
			task.spawn(add, player.Character, voice, false)
		end
	end
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	local function thing(model: Instance)
		local kind = model:GetAttribute("Enemy")
		if model:IsA("Model") and type(kind) == "string" then
			task.spawn(add, model, Rules.enemy(kind, math.random()), true)
		end
	end
	workspace.DescendantAdded:Connect(thing)
	for _, model in workspace:GetDescendants() do
		thing(model)
	end

	Net.event("HitHeard").OnClientEvent:Connect(function(_: string, position: Vector3)
		-- A moment later, so whoever dies of it cries out only once.
		task.delay(0.08, hurt, position)
	end)
	Net.event("SquadCall").OnClientEvent:Connect(function(kind: string, userId: number)
		local line = Rules.CALLS[kind]
		if line then
			-- Over the radio: as loud wherever they are.
			MenuSounds.play(`voices/{Rules.player(userId)}/{line}`, 0.4)
		end
	end)
	Net.event("Voice").OnClientEvent:Connect(function(userId: number, id: string, position: Vector3)
		local line = Rules.line(id)
		if line == nil then
			return
		end
		local player = Players:GetPlayerByUserId(userId)
		local character = player and player.Character
		local s = character and speakers[character]
		local volume = if line.loud then LOUD else SOFT
		if s then
			say(s, id, volume, Rules.reach(line), true)
		else
			-- Too far away to be loaded here, but not to be heard.
			Sfx.at(Sounds.takes(`voices/{Rules.player(userId)}/{id}`), position, volume, Rules.reach(line))
		end
	end)
end

return Voices
