--!strict
-- The players who are in this raid as drifters: who leaves them alone, and what
-- the drifters think of them afterwards. The rules are in Shared/Raid/Standing.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Health = require("./Health")
local Home = require("./Home")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local Kinds = require(ReplicatedStorage.Shared.Ai.Kinds)
local Kit = require(ReplicatedStorage.Shared.Ai.Kit)
local Saves = require("./Saves")
local Standing = require(ReplicatedStorage.Shared.Raid.Standing)

type Run = {
	standing: number,
	turned: boolean, -- hurt one of them: no friend any more
	over: boolean, -- dead or out
}

local Drifters = {}

local runs: { [Player]: Run } = {}
local random = Random.new()

local function roll(): number
	return random:NextNumber()
end

local function newUid(): string
	return HttpService:GenerateGUID(false)
end

function Drifters.is(player: Player): boolean
	return runs[player] ~= nil
end

-- Things for a run, and the clothes. The break until the next one starts now.
function Drifters.begin(player: Player): (Items.Item?, string)
	local data = Saves.data(player)
	local kind = Kinds.get("drifter")
	local uniform = kind.uniforms[math.floor(roll() * #kind.uniforms) + 1]
	if data == nil then
		return nil, uniform
	end
	local standing = data.drifter.standing
	local person = Kit.make(kind, Standing.gear(standing), roll, newUid)
	Inventory.unfind(person)
	Saves.borrow(player, person)
	data.drifter.readyAt = os.time() + math.floor(Standing.wait(standing) * Home.help(player, "pause"))
	runs[player] = { standing = standing, turned = false, over = false }
	return person, uniform
end

-- Back to being a soldier, where one raid follows the other.
function Drifters.stop(player: Player)
	runs[player] = nil
end

-- It's over for them. Returns what the drifters think now.
function Drifters.finish(player: Player, gotOut: boolean): number?
	local run, data = runs[player], Saves.data(player)
	if run == nil or data == nil or run.over then
		return nil
	end
	run.over = true
	if gotOut and not run.turned then
		Standing.change(data.drifter, Standing.OUT)
	end
	return data.drifter.standing
end

local function runOf(model: Model?): (Run?, Player?)
	local player = model and Players:GetPlayerFromCharacter(model)
	return player and runs[player], player
end

-- Whether an enemy of this kind lets this character be.
function Drifters.friend(model: Model, kind: string): boolean
	local run = runOf(model)
	return run ~= nil and not run.turned and Standing.friend(run.standing, kind)
end

-- They hurt one of the others and are nobody's friend for the rest of the raid.
function Drifters.turn(model: Model)
	local run = runOf(model)
	if run then
		run.turned = true
	end
end

local function onDeath(character: Model, death: Health.Death)
	local run, killer = runOf(death.by)
	local data = killer and Saves.data(killer)
	if run == nil or data == nil or killer == death.player then
		return
	end
	local victim = death.player and runs[death.player]
	if victim and not victim.turned then
		run.turned = true
		Standing.change(data.drifter, Standing.KILL_FRIEND)
		return
	end
	local kind = character:GetAttribute("Enemy")
	if type(kind) == "string" and Kinds.get(kind).folk == "drifter" then
		Standing.change(data.drifter, Standing.KILL_DRIFTER)
	end
end

-- Before RaidFlow, which ends the run of whoever dies.
function Drifters.start()
	Health.onDeath(onDeath)
	Players.PlayerRemoving:Connect(function(player)
		runs[player] = nil
	end)
end

return Drifters
