--!strict
-- Soldiers whose players lost the connection in the middle of a raid. They stay
-- where they are, can be shot, and wait until the raid is over.
--
-- The save says they died, so a crash or a second server can never give anybody
-- their things twice. What takes that back is in this server's memory, and it is
-- gone the moment the soldier is killed. The save has a copy (Saves.Keep) for when
-- everybody was gone and the server with them: RaidFlow says who may use it.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Body = require(ReplicatedStorage.Shared.Health.Body)
local Characters = require("./Characters")
local Health = require("./Health")
local InventoryServer = require("./InventoryServer")
local Items = require(ReplicatedStorage.Shared.Items)
local Rosters = require("./Rosters")
local Saves = require("./Saves")
local Story = require(ReplicatedStorage.Shared.Raid.Story)
local Wear = require("./Wear")

export type Sleeper = {
	raid: string,
	id: string, -- of this one loss, as in the save
	character: Model?, -- nil when it went with its server
	at: CFrame, -- the ground they stand on
	body: Body.Body,
	left: Items.Item, -- what can be searched if they are killed
	runner: any, -- what RaidFlow knows about them
	awake: boolean, -- their player is back and has everything
}

local Sleepers = {}

local STEP = 8 -- studs they may have gone since the last look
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
		character, root, body, at = again.character, nil, again.body, again.at
	elseif character and root and Health.alive(character) then
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		-- Only where the server saw them get to, or pulling the plug would be a way
		-- to be anywhere.
		local feet = (Characters.stood(player) or root.Position) - HIP
		body = Health.body(character)
		at = if look.Magnitude > 0.01 then CFrame.lookAt(feet, feet + look) else CFrame.new(feet)
		if not ((root.Position - HIP - feet).Magnitude < STEP) then
			root.CFrame = (at :: CFrame) + HIP -- first, or nothing measured from it is a number
			character:PivotTo(root.CFrame)
		end
	end
	local place = at
	if body == nil or place == nil or Saves.carried(player) == nil then
		return false
	end
	InventoryServer.let(player)
	local loss = HttpService:GenerateGUID(false)
	local _, turn = place:ToOrientation()
	local person, left = Saves.rest(player, { raid = raid, id = loss, till = till }, {
		at = { place.X, place.Y, place.Z, turn },
		body = body,
		runner = runner,
	})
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
	elseif character then
		Health.hold(character, false)
	end
	names[id] = Story.player(player)
	all[id] = {
		raid = raid,
		id = loss,
		character = character,
		at = place,
		body = body,
		left = left,
		runner = runner,
		awake = false,
	}
	return true
end

-- The server they were in is gone. They stand here instead, as the save has it.
function Sleepers.revive(id: number, away: Saves.Away)
	local keep = away.keep
	if keep then
		all[id] = {
			raid = away.raid,
			id = away.id,
			character = nil,
			at = CFrame.new(keep.at[1], keep.at[2], keep.at[3]) * CFrame.Angles(0, keep.at[4], 0),
			body = keep.body,
			left = keep.person, -- never searched: nobody stands there until they do
			runner = keep.runner,
			awake = false,
		}
	end
end

-- Everybody whose player isn't back, by user id, with the id of their loss.
function Sleepers.waiting(): { [string]: string }
	local list = {}
	for id, sleeper in all do
		if not sleeper.awake then
			list[tostring(id)] = sleeper.id
		end
	end
	return list
end

-- They stand on their own feet again.
function Sleepers.done(id: number)
	local sleeper = all[id]
	all[id] = nil
	if sleeper and sleeper.character then
		sleeper.character:Destroy()
	end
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
-- then the old one stands there and nobody can hurt it. If they are gone again
-- before that, it can be hurt again: nobody may hide by coming and going.
local function onWoken(player: Player)
	local sleeper = all[player.UserId]
	if sleeper == nil then
		return
	end
	local character = sleeper.character
	sleeper.awake = true
	if character then
		sleeper.body = Health.body(character) or sleeper.body
		Health.hold(character, true)
	end
end

function Sleepers.start()
	Health.onDeath(onDeath)
	Saves.onWoken(onWoken)
end

return Sleepers
