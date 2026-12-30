--!strict
-- Soldiers whose players lost the connection in the middle of a raid. They stay
-- where they are, can be shot, and wait until the raid is over.
--
-- The save says they died, so a crash or a second server can never give anybody
-- their things twice. What takes that back is only in this server's memory, and
-- it is gone the moment the soldier is killed.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Body = require(ReplicatedStorage.Shared.Health.Body)
local Health = require("./Health")
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Rosters = require("./Rosters")
local Saves = require("./Saves")
local Story = require(ReplicatedStorage.Shared.Raid.Story)
local Wear = require("./Wear")

export type Sleeper = {
	raid: string,
	character: Model?, -- nil once they are back, or when they left again before they stood
	at: CFrame, -- the ground they stand on
	body: Body.Body,
	left: Items.Item, -- what can be searched if they are killed
	runner: any, -- what RaidFlow knows about them
	awake: boolean, -- their player is back and has everything
}

local Sleepers = {}

local HIP = Vector3.new(0, 3, 0) -- from the ground to the middle of a body

local all: { [number]: Sleeper } = {} -- by user id
local names: { [number]: string } = {} -- also of those who were killed

function Sleepers.of(id: number): Sleeper?
	return all[id]
end

function Sleepers.name(id: number): string
	return names[id] or "?"
end

-- Leaves the soldier of this player standing. `again` is where they were when
-- they are gone once more before they stood there. False when there is nobody
-- alive to leave.
function Sleepers.rest(player: Player, raid: string, till: number, runner: any, again: Sleeper?): boolean
	local id, character = player.UserId, player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local body: Body.Body?, at: CFrame? = nil, nil
	if again then
		character, body, at = nil, again.body, again.at
	elseif character and root and Health.alive(character) then
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		local feet = root.Position - HIP
		body = Health.body(character)
		at = if look.Magnitude > 0.01 then CFrame.lookAt(feet, feet + look) else CFrame.new(feet)
	end
	local place = at
	if body == nil or place == nil or Saves.carried(player) == nil then
		return false
	end
	InventoryServer.let(player)
	local person, left =
		Saves.rest(player, { raid = raid, id = HttpService:GenerateGUID(false), till = till })
	if person == nil or left == nil then -- can't be: they carry something
		return false
	end
	if character and root then
		player.Character = nil -- or Roblox clears it away with its player
		if root:CanSetNetworkOwnership() then
			root:SetNetworkOwner(nil)
		end
		Health.sleep(character, id, person)
		Wear.follow(character, person)
	end
	names[id] = Story.player(player)
	all[id] = {
		raid = raid,
		character = character,
		at = place,
		body = body,
		left = left,
		runner = runner,
		awake = false,
	}
	return true
end

-- They stand on their own feet again.
function Sleepers.done(id: number)
	all[id] = nil
end

-- The raid is over for everybody who isn't back.
function Sleepers.over()
	for id, sleeper in table.clone(all) do
		all[id] = nil
		Saves.forget(id)
		if sleeper.character then
			sleeper.character:Destroy()
		end
	end
end

local function onDeath(character: Model, death: Health.Death)
	local id = death.sleeper
	local sleeper = id and all[id]
	if id == nil or sleeper == nil or sleeper.character ~= character then
		return
	end
	all[id] = nil
	Saves.forget(id)
	local position = sleeper.at.Position + HIP
	InventoryServer.layBody(sleeper.left, character, function()
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			position = root.Position
		end
		return position
	end)
	Wear.follow(character, sleeper.left)
	task.spawn(Rosters.over, sleeper.raid, id)
end

-- Their save is as it was. The new body comes from RaidFlow in a moment; until
-- then nobody can hurt them.
local function onWoken(player: Player)
	local sleeper = all[player.UserId]
	if sleeper == nil then
		return
	end
	local character = sleeper.character
	sleeper.awake, sleeper.character = true, nil
	if character then
		sleeper.body = Health.body(character) or sleeper.body
		character:Destroy()
	end
end

function Sleepers.start()
	Health.onDeath(onDeath)
	Saves.onWoken(onWoken)
end

return Sleepers
