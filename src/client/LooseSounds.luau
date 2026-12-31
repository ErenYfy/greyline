--!strict
-- Bottles, cans, cones and the like clatter as they are knocked about. The
-- server moves them (server/Loose); each screen hears it from how they move.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ears = require("./Ears")
local Kinds = require(ReplicatedStorage.Shared.Map.Loose)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local Tumble = require(ReplicatedStorage.Shared.Map.Tumble)

local LooseSounds = {}

local TAG = "Loose"
local FAR = Senses.carries(Senses.LOUDNESS.loose) -- studs
local GAP = 0.09 -- seconds between two knocks of one thing
local ROLLING = 0.35 -- volume

type Moving = {
	kind: Kinds.Kind,
	velocity: Vector3,
	knocked: number,
	roll: Sound?,
}

local watched: { [Instance]: { RBXScriptConnection } } = {}
local moving: { [BasePart]: Moving } = {}

local function rolling(root: BasePart, kind: Kinds.Kind): Sound?
	local takes = if kind.rolls then Sounds.takes(`loose/roll_{kind.rolls}`) else {}
	if #takes == 0 then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.SoundId = takes[1]
	sound.Looped = true
	sound.Volume = 0
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 6
	sound.RollOffMaxDistance = 60
	sound.SoundGroup = Ears.group
	sound.Parent = root
	sound:Play()
	return sound
end

local function rest(root: BasePart)
	local thing = moving[root]
	if thing then
		moving[root] = nil
		if thing.roll then
			thing.roll:Destroy()
		end
	end
end

local function changed(root: BasePart, kind: Kinds.Kind)
	if root.Anchored then
		rest(root)
	elseif moving[root] == nil then
		moving[root] = { kind = kind, velocity = Vector3.zero, knocked = 0, roll = rolling(root, kind) }
	end
end

local function forget(model: Instance)
	local connections = watched[model]
	if connections == nil then
		return
	end
	watched[model] = nil
	for _, connection in connections do
		connection:Disconnect()
	end
	for root in moving do
		if root:IsDescendantOf(model) or root.Parent == nil then
			rest(root)
		end
	end
end

local function add(model: Instance)
	local kind = Kinds[model.Name]
	if not model:IsA("Model") or kind == nil or watched[model] then
		return
	end
	-- The server picks the part it rolls on, and names it so.
	local own: RBXScriptConnection? = nil
	local function look()
		local root = model.PrimaryPart
		if own then
			own:Disconnect()
			own = nil
		end
		if root then
			own = root:GetPropertyChangedSignal("Anchored"):Connect(function()
				changed(root, kind)
			end)
			changed(root, kind)
			watched[model][2] = own :: RBXScriptConnection
		end
	end
	watched[model] = { model:GetPropertyChangedSignal("PrimaryPart"):Connect(look) }
	look()
end

local function step(root: BasePart, thing: Moving, dt: number, ear: Vector3)
	local now = root.AssemblyLinearVelocity
	local hard = Tumble.knock(thing.velocity, now, dt)
	thing.velocity = now
	thing.knocked += dt
	if hard and thing.knocked > GAP and (root.Position - ear).Magnitude < FAR then
		thing.knocked = 0
		Sfx.at(Sounds.takes(`loose/{thing.kind.sound}`), root.Position, 0.6 * hard, FAR)
	end
	if thing.roll then
		thing.roll.Volume = ROLLING * Tumble.roll(now)
	end
end

function LooseSounds.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(forget)
	for _, model in CollectionService:GetTagged(TAG) do
		add(model)
	end
	RunService.Heartbeat:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if camera == nil then
			return
		end
		local ear = camera.CFrame.Position
		for root, thing in moving do
			step(root, thing, dt, ear)
		end
	end)
end

return LooseSounds
