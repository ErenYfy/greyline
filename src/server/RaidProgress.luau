--!strict
-- What a raid does for experience and quests: kills, getting out, and leaving
-- things where a quest wants them. Counted at once, so dying doesn't undo it.
-- A drifter run counts for none of it.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Blame = require(ReplicatedStorage.Shared.Raid.Blame)
local Collection = require(ReplicatedStorage.Shared.Progress.Collection)
local Containers = require("./Containers")
local Drifters = require("./Drifters")
local Features = require(ReplicatedStorage.Shared.Features)
local GunServer = require("./GunServer")
local Hands = require("./Hands")
local Health = require("./Health")
local Home = require("./Home")
local Homecoming = require(ReplicatedStorage.Shared.Hideout.Homecoming)
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Levels = require(ReplicatedStorage.Shared.Progress.Levels)
local Mastery = require(ReplicatedStorage.Shared.Progress.Mastery)
local Measure = require(ReplicatedStorage.Shared.Gunsmith.Measure)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local Progress = require("./Progress")
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local RaidFlow = require("./RaidFlow")
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Record = require(ReplicatedStorage.Shared.Progress.Record)
local Saves = require("./Saves")
local Sight = require(ReplicatedStorage.Shared.Sight)
local Sorts = require(ReplicatedStorage.Shared.Guns.Sorts)
local Spots = require(ReplicatedStorage.Shared.Progress.Spots)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)
local Wear = require("./Wear")
local Weather = require("./Weather")

local RaidProgress = {}

local TICK = 0.25
local STILL = 2.5 -- studs you may move while hiding something

local limit = RateLimiter.new(2, 4)
local hiding: { [Player]: number } = {} -- another number stops the old one
local jobs = 0

-- The mark of a spot, when it is in reach.
local function mark(id: string, position: Vector3): BasePart?
	for _, part in CollectionService:GetTagged("QuestSpot") do
		if
			part:IsA("BasePart")
			and part:GetAttribute("Id") == id
			and (part.Position - position).Magnitude <= Spots.REACH
		then
			return part
		end
	end
	return nil
end

local function near(id: string, position: Vector3): boolean
	return mark(id, position) ~= nil
end

-- Quests say where their places are; the map knows nothing of them.
local function marks()
	local there: { [unknown]: boolean } = {}
	for _, part in CollectionService:GetTagged("QuestSpot") do
		there[part:GetAttribute("Id")] = true
	end
	for _, spot in Spots.list do
		local at = Spots.at(spot)
		if Spots.here(spot) and not there[spot.id] then
			local part = Instance.new("Part")
			part.Name = spot.id
			part.Size = Vector3.one
			part.Position = at
			part.Transparency = 1
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			part:SetAttribute("Id", spot.id)
			part.Parent = workspace
			part:AddTag("QuestSpot")
		end
	end
end

-- The first task here whose item this player carries.
local function possible(player: Player, spot: string): Quests.Step?
	local progress, person = Progress.of(player), InventoryServer.person(player)
	if progress and person and not Drifters.is(player) then
		for _, step in Quests.placing(progress, spot) do
			local task = step.quest.tasks[step.task]
			if Quests.ready(person, task) then
				return step
			end
		end
	end
	return nil
end

local function stop(player: Player)
	if hiding[player] then
		hiding[player] = nil
		Hands.free(player, "quest")
		Net.event("QuestPlace"):FireClient(player, nil)
	end
end

local function finish(player: Player, spot: string)
	local step = possible(player, spot)
	local progress, person = Progress.of(player), InventoryServer.person(player)
	if step and progress and person and Quests.place(progress, step, person) then
		InventoryServer.touched(player)
		Progress.send(player)
		step.count = 1
		Progress.tellSteps(player, { step })
	end
end

local function onPlace(player: Player, spot: unknown)
	if not limit:allow(player, os.clock()) then
		return
	elseif spot == nil then
		stop(player)
		return
	end
	local body = Near.standing(player)
	if body == nil or hiding[player] or not Validate.string(spot, 40) then
		return
	end
	local id, from = spot :: string, body.Position
	local step = if near(id, from) then possible(player, id) else nil
	if step == nil then
		return
	end
	local wanted = step.quest.tasks[step.task]
	local item = if wanted.kind == "place" then wanted.item else Quests.CAMERA
	if not Hands.take(player, "quest", `place {item}`) then
		return
	end
	local takes = Quests.takes(wanted)
	jobs += 1
	local job = jobs
	hiding[player] = job
	Net.event("QuestPlace"):FireClient(player, workspace:GetServerTimeNow() + takes, takes, item)
	task.spawn(function()
		local waited = 0
		while waited < takes do
			waited += task.wait(TICK) or TICK
			if hiding[player] ~= job then
				return
			end
			local now = Near.standing(player)
			if now == nil or (now.Position - from).Magnitude > STILL then
				stop(player)
				return
			end
		end
		finish(player, id)
		stop(player)
	end)
end

-- Takes the thing a quest wants from where it lies.
local function onTake(player: Player, spot: unknown)
	if not limit:allow(player, os.clock()) or not Validate.string(spot, 40) then
		return
	elseif Drifters.is(player) then
		Progress.say(player, "Quests are for your own soldier, not for a drifter")
		return
	end
	local id, body, progress = spot :: string, Near.standing(player), Progress.of(player)
	local def, part = Spots.get(id), body and mark(id, body.Position)
	if body == nil or part == nil or progress == nil or def == nil then
		return
	elseif def.inside and not Containers.opened(part.Position) then
		return
	elseif not def.inside and not Sight.reaches(body.Position, part.Position) then
		return -- through a wall or the floor
	end
	for _, step in Quests.finding(progress, id) do
		local task = step.quest.tasks[step.task]
		Quests.pick(progress, step)
		Progress.send(player)
		if task.kind == "fetch" then
			Progress.say(player, `You have {task.name}. It counts once you are out`)
		end
	end
end

-- They shot one of their own squad. Between friends on Roblox that stays between
-- them; anybody else pays for it. Yields.
local function blame(player: Player, mate: number)
	local asked, friends = pcall(function()
		return player:IsFriendsWithAsync(mate)
	end)
	local data = Saves.data(player)
	if asked and friends then
		Progress.say(player, "You killed your own squad mate")
		return
	end
	if data == nil then
		return
	end
	local alone = Blame.add(data.blame, os.time())
	Progress.changed(player, function(progress)
		progress.xp = Blame.xp(progress.xp)
	end)
	Progress.say(
		player,
		if alone > 0
			then `You killed your own squad mate again. No squads for {alone // 60} minutes`
			else "You killed your own squad mate. Next time you play alone for a while"
	)
end

local function onDeath(character: Model, death: Health.Death)
	local killer = death.by and Players:GetPlayerFromCharacter(death.by)
	if death.player then
		stop(death.player)
	end
	if killer == nil or killer == death.player or Drifters.is(killer) then
		return
	elseif
		(death.player and RaidFlow.sameSquad(killer, death.player))
		or (death.sleeper and RaidFlow.mateOf(killer, death.sleeper))
	then
		local mate = if death.player then death.player.UserId else death.sleeper
		task.spawn(blame, killer, mate :: number)
		return
	end
	local kind = character:GetAttribute("Enemy")
	local soldier = death.sleeper ~= nil or (death.player ~= nil and not Drifters.is(death.player))
	local who = if soldier then "player" elseif type(kind) == "string" then kind else "drifter"
	local head = death.zone == "head"
	Progress.addXp(killer, Levels.kill(who, head) * Home.help(killer, "xp"))
	local body = character:FindFirstChild("HumanoidRootPart")
	local progress, from = Progress.of(killer), Near.standing(killer)
	if progress then
		local far: number? = nil
		if death.cause == "shot" and from and body and body:IsA("BasePart") then
			far = (body.Position - from.Position).Magnitude
		end
		local gun = if death.cause == "shot" then GunServer.held(killer) else nil
		local quiet = gun ~= nil
			and gun.id == Sorts.named(death.weapon)
			and Measure.kinds(gun).suppressor == true
		local with = if death.cause == "shot" then Sorts.named(death.weapon) else nil
		local knew = if with then Mastery.levelOf(Mastery.kills(progress.record, with)) else 0
		Record.kill(progress.record, who, head, far, with)
		if with then
			local knows, def = Mastery.levelOf(Mastery.kills(progress.record, with)), Items.get(with)
			if knows > knew and def then
				Progress.say(killer, `{def.name}  ·  you know it better, level {knows}`)
			end
		end
		Progress.awards(killer)
		Progress.count(killer, {
			kind = "kill",
			who = who,
			head = head,
			with = death.cause,
			at = if body and body:IsA("BasePart") then body.Position else nil,
			wearing = if soldier or death.player then nil else Wear.uniform(character),
			gun = with,
			far = if far then far / Record.STUDS else nil,
			night = Weather.night(),
			from = if from then from.Position else nil,
			quiet = quiet,
		})
	end
end

local function onOut(player: Player, result: RaidFlow.Result)
	stop(player)
	local progress = Progress.of(player)
	if progress and result.standing then
		progress.record.runs += 1
	elseif progress then
		Record.raid(progress.record, {
			outcome = result.outcome,
			exit = result.exit,
			time = result.time,
			kills = result.players + result.enemies,
			found = result.found,
			through = if result.through then true else nil,
			things = if result.outcome == "extracted" then Homecoming.keep(result.haul) else nil,
		})
	end
	if result.outcome == "extracted" and result.exitId and result.standing == nil then
		Progress.addXp(player, Levels.out(result.through == true, result.found) * Home.help(player, "xp"))
		Progress.count(player, { kind = "extract", exit = result.exitId })
	end
	local data, new = Saves.data(player), result.new or {}
	if progress and data and #new > 0 then
		progress.record.kinds = Collection.kinds(data.brought)
		Progress.addXp(player, Collection.worth(new))
	end
	if progress and result.standing == nil then
		Progress.tellSteps(player, Quests.home(progress, result.outcome == "extracted"))
	end
	Progress.send(player)
end

function RaidProgress.start()
	if Features.quests then
		marks()
	end
	Health.onDeath(onDeath)
	RaidFlow.onOut(onOut)
	Net.event("QuestPlace").OnServerEvent:Connect(onPlace)
	Net.event("QuestTake").OnServerEvent:Connect(onTake)
	Players.PlayerRemoving:Connect(function(player)
		hiding[player] = nil
		limit:forget(player)
	end)
end

return RaidProgress
