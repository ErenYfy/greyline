--!strict
-- Doors, locked doors and locked stashes.
--
-- Every doorway from the greybox has a hinged door with an "Open"/"Close"
-- prompt. A locked door shows "Unlock" and the key it needs; unlocking spends
-- one use of a matching key the player carries (rig, pockets, backpack or
-- secure container) and keeps the door unlocked for the rest of the raid.
-- Locked stashes work the same way and then become normal searchable crates.
-- The server moves the doors; clients only see the result.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

local Items = require(ReplicatedStorage.Shared.Items)
local Keys = require(ReplicatedStorage.Shared.Keys)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local Inventory = require(ServerScriptService.Common.Inventory)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local Greybox = require(script.Parent.Greybox)
local RaidPlayers = require(script.Parent.RaidPlayers)
local WorldContainers = require(script.Parent.WorldContainers)

local SWING_SECONDS = 0.45
local DOOR_REACH = 8
local UNLOCK_HOLD = 1.2

export type DoorEvent = {
	kind: "open" | "close" | "unlock",
	position: Vector3,
	part: BasePart,
	-- The player who did it (nil for NPCs or scripts).
	by: Player?,
}

export type Options = {
	-- Push the player's inventory after a key use is spent or a key is used up.
	pushInventory: (player: Player) -> (),
}

type Door = {
	part: BasePart,
	hinge: CFrame,
	offset: CFrame, -- closed door relative to the hinge
	name: string,
	lock: string?,
	isOpen: boolean,
	moving: boolean,
	prompt: ProximityPrompt,
}

local Locks = {}

local unlocked: { [string]: boolean } = {}
local doors: { Door } = {}
local listeners: { (DoorEvent) -> () } = {}
local options: Options? = nil

local function emit(event: DoorEvent)
	for _, callback in table.clone(listeners) do
		task.spawn(callback, event)
	end
end

-- Listen for door movement and unlocks (e.g. to emit noise for the AI).
-- Returns a function that stops listening.
function Locks.onDoor(callback: (DoorEvent) -> ()): () -> ()
	table.insert(listeners, callback)
	return function()
		local i = table.find(listeners, callback)
		if i ~= nil then
			table.remove(listeners, i)
		end
	end
end

function Locks.isUnlocked(lockId: string): boolean
	return unlocked[lockId] == true
end

local function canAct(player: Player): boolean
	local state = RaidPlayers.get(player)
	return state ~= nil and state.alive and not state.finished
end

local function keyName(lockId: string): string
	local lock = Keys.get(lockId)
	local def = if lock then Items.get(lock.key) else nil
	return if def then def.name else "a key"
end

-- Spend one use of the key for `lockId` from what the player carries.
local function useKey(player: Player, lockId: string): boolean
	local lock = Keys.get(lockId)
	local data = PlayerData.get(player)
	if lock == nil or data == nil then
		return false
	end
	local grids: { Types.GridState } = {}
	for _, holder in Inventory.carriedGrids(data) do
		table.insert(grids, holder.grid)
	end
	table.insert(grids, data.secure)
	local key = Keys.find(grids, lock.key)
	if key == nil then
		Net.fireClient("Notify", player, `Locked. Needs the {keyName(lockId)}.`)
		return false
	end
	if Keys.spend(key) then
		Inventory.removeFromPlayer(data, key.uid)
		for slot, uid in data.loadout.quickSlots do
			if uid == key.uid then
				data.loadout.quickSlots[slot] = nil
			end
		end
		Net.fireClient("Notify", player, `Unlocked. The {keyName(lockId)} is worn out.`)
	else
		local left = Keys.usesLeft(key) or 0
		Net.fireClient(
			"Notify",
			player,
			`Unlocked. {left} use{if left == 1 then "" else "s"} left on the key.`
		)
	end
	local opts = options
	if opts ~= nil then
		opts.pushInventory(player)
	end
	return true
end

local function setPrompt(door: Door)
	local prompt = door.prompt
	local lockId = door.lock
	if lockId ~= nil and not unlocked[lockId] then
		prompt.ActionText = "Unlock"
		prompt.ObjectText = `Needs {keyName(lockId)}`
		prompt.HoldDuration = UNLOCK_HOLD
	else
		prompt.ActionText = if door.isOpen then "Close" else "Open"
		prompt.ObjectText = door.name
		prompt.HoldDuration = 0
	end
end

local function setPathing(door: Door)
	-- Unlocked doors don't block AI paths; NPC movers call Locks.openNear on the way.
	local passable = door.lock == nil or unlocked[door.lock :: string] == true
	local modifier = door.part:FindFirstChildOfClass("PathfindingModifier")
	if passable and modifier == nil then
		local m = Instance.new("PathfindingModifier")
		m.Label = "Door"
		m.PassThrough = true
		m.Parent = door.part
	elseif not passable and modifier ~= nil then
		modifier:Destroy()
	end
end

-- Swing a door. It opens away from `from` so it never swings into whoever opened it.
local function swing(door: Door, open: boolean, from: Vector3?, by: Player?)
	if door.moving or door.isOpen == open then
		return
	end
	door.moving = true
	door.isOpen = open
	door.part.CanCollide = false
	local target = door.hinge * door.offset
	if open then
		local side = if from then (from - door.hinge.Position):Dot(door.hinge.RightVector) else 1
		local angle = if side >= 0 then math.rad(90) else math.rad(-90)
		target = door.hinge * CFrame.Angles(0, angle, 0) * door.offset
	end
	setPrompt(door)
	local tween = TweenService:Create(
		door.part,
		TweenInfo.new(SWING_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = target }
	)
	tween.Completed:Connect(function()
		door.moving = false
		-- Open doors stand against the wall and don't trap anyone; closed ones block.
		door.part.CanCollide = not door.isOpen
	end)
	tween:Play()
	local kind: "open" | "close" = if open then "open" else "close"
	emit({ kind = kind, position = door.part.Position, part = door.part, by = by })
end

local function unlock(lockId: string)
	unlocked[lockId] = true
	for _, door in doors do
		if door.lock == lockId then
			setPrompt(door)
			setPathing(door)
		end
	end
end

local function onTriggered(door: Door, player: Player)
	if not canAct(player) or door.moving then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root == nil or (root.Position - door.part.Position).Magnitude > DOOR_REACH + 4 then
		return
	end
	local lockId = door.lock
	if lockId ~= nil and not unlocked[lockId] then
		if not useKey(player, lockId) then
			return
		end
		unlock(lockId)
		emit({ kind = "unlock", position = door.part.Position, part = door.part, by = player })
		swing(door, true, root.Position, player)
		return
	end
	swing(door, not door.isOpen, root.Position, player)
end

-- Opens every unlocked, closed door within `radius` of `position` (for NPCs
-- walking through doorways). Returns how many started opening.
function Locks.openNear(position: Vector3, radius: number): number
	local count = 0
	for _, door in doors do
		local lockId = door.lock
		local isLocked = lockId ~= nil and not unlocked[lockId]
		if not door.isOpen and not isLocked and (door.part.Position - position).Magnitude <= radius then
			swing(door, true, position, nil)
			count += 1
		end
	end
	return count
end

-- Registers a locked stash: an "Unlock" prompt replaces the search prompt until a key opens it.
function Locks.stash(lockId: string, container: WorldContainers.Container)
	assert(Keys.get(lockId) ~= nil, `unknown lock {lockId}`)
	if unlocked[lockId] then
		return
	end
	WorldContainers.setLocked(container.id, true)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LockPrompt"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.ActionText = "Unlock"
	prompt.ObjectText = `Needs {keyName(lockId)}`
	prompt.HoldDuration = UNLOCK_HOLD
	prompt.MaxActivationDistance = DOOR_REACH
	prompt.RequiresLineOfSight = true
	prompt.Parent = container.part
	prompt.Triggered:Connect(function(player)
		if not canAct(player) or unlocked[lockId] then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root == nil or (root.Position - container.part.Position).Magnitude > DOOR_REACH + 4 then
			return
		end
		if useKey(player, lockId) then
			unlock(lockId)
			prompt:Destroy()
			WorldContainers.setLocked(container.id, false)
			emit({ kind = "unlock", position = container.part.Position, part = container.part, by = player })
		end
	end)
end

function Locks.start(spots: { Greybox.DoorSpot }, opts: Options)
	options = opts
	for _, spot in spots do
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "DoorPrompt"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.MaxActivationDistance = DOOR_REACH
		prompt.RequiresLineOfSight = false
		prompt.Parent = spot.part
		local door: Door = {
			part = spot.part,
			hinge = spot.hinge,
			offset = spot.hinge:ToObjectSpace(spot.part.CFrame),
			name = spot.name,
			lock = spot.lock,
			isOpen = false,
			moving = false,
			prompt = prompt,
		}
		if spot.lock ~= nil then
			assert(Keys.get(spot.lock :: string) ~= nil, `unknown lock {spot.lock}`)
		end
		table.insert(doors, door)
		setPrompt(door)
		setPathing(door)
		prompt.Triggered:Connect(function(player)
			onTriggered(door, player)
		end)
	end
end

return Locks
