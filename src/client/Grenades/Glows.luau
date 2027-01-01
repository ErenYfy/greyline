--!strict
-- Flares and light sticks that burn: how the light wavers and gets weaker, the
-- flame, its hiss. The light itself is the server's (server/Lit), so everybody
-- has the same. Your own hand has one right here, without the wait.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ears = require("../Ears")
local Flicker = require(ReplicatedStorage.Shared.Effects.Flicker)
local Flight = require(ReplicatedStorage.Shared.Grenades.Flight)
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Kinds = require(ReplicatedStorage.Shared.Grenades)
local Pool = require("../Effects/Pool")
local Rules = require(ReplicatedStorage.Shared.Speed)
local Sfx = require("../Sfx")
local Speed = require("../Speed")

type Flame = { spot: Pool.Spot?, hiss: Sound?, at: Attachment }
type Burning = { part: BasePart, light: PointLight, kind: Kinds.Grenade, till: number, flame: Flame }
export type Own = {
	step: (self: Own, item: CFrame, now: number) -> (),
	destroy: (self: Own) -> (),
}

local Glows = {}

local FAR = 450 -- studs
local HEARD = 90
local DIP = 0.55 -- in the own hand it would only blind
local LOST = 3 -- studs between where it lies here and there

local burning: { [Instance]: Burning } = {}
local lying: { { position: Vector3, at: CFrame, till: number } } = {}
local folder: Folder

local function flame(kind: Kinds.Grenade, parent: BasePart, own: boolean): Flame
	local at = Instance.new("Attachment")
	at.Name = "Flame"
	at.Parent = parent
	if kind.kind ~= "flare" then
		return { at = at }
	end
	local spot = Pool.spot("flare", parent)
	-- Close to the eye only the jet and the sparks, or it hides the way.
	if own then
		spot.emitters[2].Transparency = NumberSequence.new(1)
		spot.emitters[4].Transparency = NumberSequence.new(1)
	end
	local hiss: Sound? = nil
	if #HandSounds.flare_burn > 0 then
		local sound = Instance.new("Sound")
		sound.SoundId, sound.Looped = HandSounds.flare_burn[1], true
		sound.Volume = if own then 0.35 else 0.6
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance, sound.RollOffMaxDistance = 4, HEARD
		sound.SoundGroup = Ears.group
		sound.Parent = parent
		sound:Play()
		hiss = sound
	end
	return { spot = spot, hiss = hiss, at = at }
end

local function feed(f: Flame, on: boolean, strong: number)
	local spot = f.spot
	if spot then
		for i, puff in spot.recipe.puffs do
			spot.emitters[i].Rate = Rules.count(puff.count, Speed.now().puffs, puff.vital) * strong
			spot.emitters[i].Enabled = on and strong > 0
		end
	end
	if f.hiss then
		f.hiss.PlaybackSpeed = 0.75 + 0.25 * strong
	end
end

-- A flare never burns evenly; a stick does.
local function waver(kind: Kinds.Grenade, left: number, seed: number): number
	local glow = Kinds.glow(kind, left)
	return if kind.kind == "flare" then glow * Flicker.fire(left * 1.7, seed) else glow
end

local function add(part: Instance)
	local id = part:GetAttribute("Kind")
	local kind = if type(id) == "string" then Kinds.get(id) else nil
	local light = part:WaitForChild("PointLight", 5)
	if
		kind
		and kind.light
		and part:IsA("BasePart")
		and light
		and light:IsA("PointLight")
		and burning[part] == nil
		and part:IsDescendantOf(workspace)
	then
		burning[part] = {
			part = part,
			light = light,
			kind = kind,
			till = part:GetAttribute("Till") :: number,
			flame = flame(kind, part, false),
		}
	end
end

-- Its side on the ground, pointing somewhere along it.
function Glows.lies(kind: Kinds.Grenade, position: Vector3, turn: CFrame): CFrame
	local light = kind.light :: Kinds.Light
	local way = turn.UpVector * Vector3.new(1, 0, 1)
	way = if way.Magnitude > 0.05 then way.Unit else Vector3.xAxis
	local middle = position + Vector3.new(0, light.thick - Flight.OVER, 0)
	-- The item stands on its foot, so its own up is along the ground now.
	return CFrame.fromMatrix(middle, way:Cross(Vector3.yAxis), way) * CFrame.new(0, -kind.middle, 0)
end

-- Which way the one lies that came to rest here, so that its end burns.
function Glows.rests(position: Vector3, at: CFrame)
	table.insert(lying, { position = position, at = at, till = os.clock() + 400 })
end

-- The one in your own hand, until it's thrown.
function Glows.own(kind: Kinds.Grenade): Own
	local gives = kind.light :: Kinds.Light
	local part = Instance.new("Part")
	part.Name = "OwnGlow"
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Transparency, part.Size = 1, Vector3.one * 0.1
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Shadows = gives.colour, gives.range, false
	light.Parent = part
	part.Parent = folder
	local own = flame(kind, part, true)
	local lit = os.clock()
	Sfx.at(
		if kind.kind == "flare" then HandSounds.flare_light else HandSounds.stick_crack,
		part.Position,
		0.7,
		60
	)
	local self = {}
	function self.step(_: any, item: CFrame, now: number)
		local top = if kind.kind == "flare" then kind.middle * 2 else kind.middle
		part.CFrame = item * CFrame.new(0, top * HandPose.LARGER, 0)
		if own.spot then
			own.spot.at.CFrame = CFrame.lookAt(Vector3.zero, Vector3.yAxis, Vector3.xAxis)
		end
		local left = gives.seconds - (now - lit)
		light.Brightness = gives.bright * DIP * waver(kind, left, 0) * math.min(1, (now - lit) / 0.25)
		feed(own, true, Kinds.glow(kind, left))
	end
	function self.destroy(_: any)
		part:Destroy()
	end
	return self :: any
end

local function step()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local now, clock = workspace:GetServerTimeNow(), os.clock()
	local me = Players.LocalPlayer.UserId
	for i = #lying, 1, -1 do
		if clock > lying[i].till then
			table.remove(lying, i)
		end
	end
	for _, b in burning do
		local left = b.till - now
		local mine = b.part:GetAttribute("Holder") == me
		local on = not mine and (b.part.Position - camera.CFrame.Position).Magnitude < FAR
		b.light.Brightness = if mine
			then 0
			else (b.kind.light :: Kinds.Light).bright * waver(b.kind, left, b.till % 1)
		feed(b.flame, on, Kinds.glow(b.kind, left))
		if b.flame.hiss then
			b.flame.hiss.Volume = if mine then 0 else 0.6
		end
		local spot, lies = b.flame.spot, b.part:GetAttribute("Lies")
		if spot and typeof(lies) == "Vector3" then
			for _, one in lying do
				if (one.position - lies).Magnitude < LOST then
					local tip = one.at * CFrame.new(0, b.kind.middle * 2, 0)
					local way = tip.UpVector + Vector3.new(0, 0.5, 0)
					spot.at.WorldCFrame = CFrame.lookAt(tip.Position, tip.Position + way)
				end
			end
		elseif spot then
			spot.at.CFrame = CFrame.lookAt(Vector3.zero, Vector3.yAxis, Vector3.xAxis)
		end
	end
end

function Glows.start()
	folder = Instance.new("Folder")
	folder.Name = "Glows"
	folder.Parent = workspace
	CollectionService:GetInstanceAddedSignal("Lit"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Lit"):Connect(function(part)
		burning[part] = nil
	end)
	for _, part in CollectionService:GetTagged("Lit") do
		task.spawn(add, part)
	end
	RunService.Heartbeat:Connect(step)
end

return Glows
