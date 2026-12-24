--!strict
-- What a player's load and skills do to them in a raid, and how skills are
-- trained. Others read the results as attributes on the character: LoadSpeed,
-- LoadNoSprint, LoadShare, SkillLegs, SkillRecoil, SkillTreat, SkillHands, SkillSearch.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Characters = require("./Characters")
local Daily = require(ReplicatedStorage.Shared.Progress.Daily)
local Health = require("./Health")
local Home = require("./Home")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Movement = require(ReplicatedStorage.Shared.Movement)
local Progress = require("./Progress")
local Rooms = require(ReplicatedStorage.Shared.Hideout.Rooms)
local Skills = require(ReplicatedStorage.Shared.Progress.Skills)
local Stamina = require(ReplicatedStorage.Shared.Stamina)

local Fitness = {}

local TICK = 0.5
local KIND = 0.6 -- the server's own count tires this much slower than the player
local RUN_STUDS = 40 -- sprinted for one point of Endurance
local HAUL_STUDS = 40 -- walked with a full load for one point of Strength
local FAR = 40 -- studs in one tick: that was no walking
local POINTS = { found = 1.5, hit = 4, treated = 12, round = 0.5, upClose = 12 }

type Runner = {
	character: Model,
	at: Vector3,
	stamina: Stamina.Stamina,
	given: { [string]: number }, -- training so far in this raid
}

-- What in the hideout makes a skill grow faster.
local HELPS: { [string]: Rooms.Help } = {
	endurance = "train_body",
	strength = "train_body",
	recoil = "train_guns",
	medic = "train_hands",
	hands = "train_hands",
	search = "train_hands",
}

local runners: { [Player]: Runner } = {}

local function show(player: Player, character: Model)
	local progress = Progress.of(player)
	if progress then
		local saved = progress.skills
		character:SetAttribute("SkillLegs", Skills.effect(saved, "endurance") * Home.help(player, "breath"))
		character:SetAttribute("SkillRecoil", Skills.effect(saved, "recoil"))
		character:SetAttribute("SkillTreat", Skills.effect(saved, "medic") * Home.help(player, "treat"))
		character:SetAttribute("SkillHands", Skills.effect(saved, "hands"))
		character:SetAttribute("SkillSearch", Skills.effect(saved, "search"))
	end
end

function Fitness.train(player: Player, id: Skills.Id, points: number)
	local runner, progress = runners[player], Progress.of(player)
	if runner == nil or progress == nil then
		return
	end
	local before = Skills.level(progress.skills, id)
	local more = points * Home.help(player, HELPS[id])
	runner.given[id] = Skills.train(progress.skills, id, more, runner.given[id] or 0, Daily.day(os.time()))
	local after = Skills.level(progress.skills, id)
	if after > before then
		show(player, runner.character)
		Progress.send(player)
		for _, def in Skills.list do
			if def.id == id then
				Progress.say(player, `{def.name}  ·  level {after}`)
			end
		end
	end
end

local function step(player: Player, runner: Runner, dt: number)
	local character = runner.character
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	local person, progress = InventoryServer.person(player), Progress.of(player)
	if humanoid == nil or root == nil or humanoid.Health <= 0 or person == nil or progress == nil then
		return
	end
	local load = Stamina.load(Inventory.weight(person), Skills.effect(progress.skills, "strength"))
	character:SetAttribute("LoadSpeed", load.speed)
	character:SetAttribute("LoadShare", load.share)

	local moved = ((root.Position - runner.at) * Vector3.new(1, 0, 1)).Magnitude
	runner.at = root.Position
	local hurt = Movement.hurt(character)
	local ran = moved < FAR and moved / dt > (Movement.WALK + 2) * hurt.speed
	Stamina.step(runner.stamina, dt * (if ran then KIND else 1 / KIND), {
		sprinting = ran,
		jumped = false,
		aiming = false,
		load = load.share,
		legs = Skills.effect(progress.skills, "endurance") * Home.help(player, "breath"),
		slow = false,
	})
	-- An honest player ran out of breath long before this.
	character:SetAttribute("LoadNoSprint", not load.sprint or not Stamina.canSprint(runner.stamina))
	if ran then
		Fitness.train(player, "endurance", moved / RUN_STUDS)
		Health.strain(character, dt)
	end
	if moved < FAR and moved > 0.5 and load.share > 0 then
		Fitness.train(player, "strength", moved / HAUL_STUDS * load.share)
	end
end

function Fitness.start()
	Characters.onSpawn(function(player, character)
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		runners[player] = {
			character = character,
			at = if root then root.Position else Vector3.zero,
			stamina = Stamina.new(),
			given = {},
		}
		show(player, character)
	end)
	Health.onHurt(function(character, by)
		local player = by and Players:GetPlayerFromCharacter(by)
		-- Only with a gun in the hands; a grenade teaches nothing about recoil.
		if player and by and character ~= by and by:GetAttribute("Holding") then
			if by:GetAttribute("HandsBusy") == nil then
				Fitness.train(player, "recoil", POINTS.hit)
			end
		end
	end)
	Health.onDeath(function(_, death)
		local player = death.by and Players:GetPlayerFromCharacter(death.by)
		if player and death.cause == "melee" then
			Fitness.train(player, "strength", POINTS.upClose)
		end
	end)
	Health.onTreated(function(player)
		Fitness.train(player, "medic", POINTS.treated)
	end)
	InventoryServer.onRound(function(player)
		Fitness.train(player, "hands", POINTS.round)
	end)
	InventoryServer.onFound(function(player)
		Fitness.train(player, "search", POINTS.found)
	end)
	Players.PlayerRemoving:Connect(function(player)
		runners[player] = nil
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= TICK then
			for player, runner in runners do
				if player.Character == runner.character then
					step(player, runner, waited)
				end
			end
			waited = 0
		end
	end)
end

return Fitness
