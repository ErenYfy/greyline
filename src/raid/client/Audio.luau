--!strict
-- 3D game audio on the client. Sound ids come from SoundBank; entries with an
-- empty id (not uploaded yet) are skipped silently.
--   gunshots   distance tier (near / mid / far), suppressed variants, an
--              indoor or outdoor tail, delayed by the speed of sound
--   occlusion  a ray from the listener to the source; if a wall is in the way
--              the sound is muffled (EqualizerSoundEffect) and quieter
--   footsteps  for every character, by Humanoid.FloorMaterial and stance; the
--              stock Roblox running sound is muted
--   foley      2D weapon handling sounds for the local player
--   channels   every sound plays through the "quiet" or "loud" SoundGroup
--              (Hearing.luau); HeadsetHearing sets their effects from the
--              worn headset

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GunFeel = require(ReplicatedStorage.Shared.GunFeel)
local Hearing = require(ReplicatedStorage.Shared.Hearing)
local Perception = require(ReplicatedStorage.Shared.Perception)
local SoundBank = require(ReplicatedStorage.Shared.SoundBank)
local Stance = require(ReplicatedStorage.Shared.Stance)
local Types = require(ReplicatedStorage.Shared.Types)

local player = Players.LocalPlayer

local Audio = {}

export type PlayOptions = {
	volume: number?, -- multiplier
	pitch: number?, -- multiplier
	muffled: boolean?,
	delay: number?,
	-- SoundGroup to play through (default: Hearing.channelFor(key)).
	channel: Hearing.Channel?,
}

local CEILING_CHECK = 45 -- studs up to look for a roof
local FOOTSTEP_RANGE = 140
local MUFFLE_VOLUME = 0.5

local random = Random.new()

local groups: { [Hearing.Channel]: SoundGroup } = {}

-- The SoundGroup of a channel (made on first use, under SoundService).
function Audio.group(channel: Hearing.Channel): SoundGroup
	local existing = groups[channel]
	if existing ~= nil then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = if channel == "loud" then "GreylineLoud" else "GreylineQuiet"
	group.Volume = 1
	group.Parent = SoundService
	groups[channel] = group
	return group
end

local function listener(): Vector3
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

local function rayParams(extra: { Instance }?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list: { Instance } = {}
	local camera = Workspace.CurrentCamera
	if camera then
		table.insert(list, camera)
	end
	for _, p in Players:GetPlayers() do
		local c = p.Character
		if c then
			table.insert(list, c)
		end
	end
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then
		table.insert(list, npcs)
	end
	if extra then
		for _, e in extra do
			table.insert(list, e)
		end
	end
	params.FilterDescendantsInstances = list
	params.IgnoreWater = true
	return params
end

-- True when a wall sits between the listener and `position`.
function Audio.occluded(position: Vector3): boolean
	local from = listener()
	local offset = position - from
	if offset.Magnitude < 2 then
		return false
	end
	local hit = Workspace:Raycast(from, offset, rayParams())
	return hit ~= nil and (hit.Position - position).Magnitude > 1.5
end

-- True when there is a roof above `position`.
function Audio.indoors(position: Vector3): boolean
	local hit = Workspace:Raycast(position, Vector3.new(0, CEILING_CHECK, 0), rayParams())
	return hit ~= nil
end

local function configure(sound: Sound, key: string, entry: SoundBank.Entry, options: PlayOptions?)
	local o: PlayOptions = options or {}
	sound.SoundId = entry.id
	sound.SoundGroup = Audio.group(o.channel or Hearing.channelFor(key))
	sound.Volume = entry.volume * (o.volume or 1) * (if o.muffled then MUFFLE_VOLUME else 1)
	sound.PlaybackSpeed = (entry.pitch or 1) * (o.pitch or 1) * random:NextNumber(0.96, 1.04)
	if o.muffled then
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -22
		eq.MidGain = -8
		eq.LowGain = 2
		eq.Parent = sound
	end
end

local function start(sound: Sound, entry: SoundBank.Entry, holder: Instance)
	local done = false
	local function finish()
		if not done then
			done = true
			holder:Destroy()
		end
	end
	sound.Ended:Connect(finish)
	sound:Play()
	-- Trimmed entries stop early; everything is cleaned up eventually.
	task.delay(entry.duration or 10, finish)
end

-- Play a positional sound at `position`.
function Audio.play3d(key: string, position: Vector3, options: PlayOptions?)
	local entry = SoundBank.get(key)
	if entry == nil or entry.id == "" then
		return
	end
	local function go()
		local att = Instance.new("Attachment")
		att.Name = "Sfx"
		att.Position = position -- Terrain sits at the origin
		local sound = Instance.new("Sound")
		configure(sound, key, entry, options)
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = entry.minDistance or 8
		sound.RollOffMaxDistance = entry.maxDistance or 300
		sound.Parent = att
		att.Parent = Workspace.Terrain
		start(sound, entry, att)
	end
	local delay = if options then options.delay else nil
	if delay ~= nil and delay > 0.01 then
		task.delay(delay, go)
	else
		go()
	end
end

-- Play a non-positional sound (local weapon handling).
function Audio.play2d(key: string, options: PlayOptions?)
	local entry = SoundBank.get(key)
	if entry == nil or entry.id == "" then
		return
	end
	local sound = Instance.new("Sound")
	configure(sound, key, entry, options)
	sound.Parent = SoundService
	start(sound, entry, sound)
end

function Audio.foley(name: string)
	Audio.play2d(`foley.{name}`)
end

-- A gunshot heard by this client. `isLocal` = fired by this player.
function Audio.gunshot(weaponId: string, origin: Vector3, suppressed: boolean, isLocal: boolean)
	local distance = if isLocal then 0 else (origin - listener()).Magnitude
	local tier = SoundBank.tier(distance)
	local key = SoundBank.gunshotKey(weaponId, suppressed, tier)
	local indoor = Audio.indoors(origin) or (not isLocal and Audio.indoors(listener()))
	local tail = SoundBank.tailKey(indoor, suppressed)
	-- Close shots go through the loud channel (hearing protection), distant ones the quiet one.
	local channel = Hearing.gunshotChannel(tier)
	if isLocal then
		Audio.play2d(key, { channel = channel })
		Audio.play2d(tail, { channel = channel })
		return
	end
	local muffled = Audio.occluded(origin)
	local delay = distance / SoundBank.SPEED_OF_SOUND
	local options: PlayOptions = { muffled = muffled, delay = delay, channel = channel }
	Audio.play3d(key, origin, options)
	Audio.play3d(tail, origin, options)
end

-- A round passing close by: crack if supersonic, whiz if not.
function Audio.flyby(position: Vector3, supersonic: boolean)
	Audio.play3d(if supersonic then "crack" else "whiz", position)
end

function Audio.impact(position: Vector3, materialName: string, flesh: boolean)
	if (position - listener()).Magnitude > 400 then
		return
	end
	Audio.play3d(SoundBank.impactKey(materialName, flesh), position, { muffled = Audio.occluded(position) })
end

-- Footsteps -----------------------------------------------------------------

type Walker = { last: Vector3?, travelled: number }

local walkers: { [Model]: Walker } = {}
local localStance: () -> Types.Stance = function()
	return "stand"
end

local SPRINT_SPEED = 14.5 -- studs/s; faster than this counts as sprinting

-- The stock character sounds script plays a looping "Running" sound; silence it
-- so only our surface footsteps are heard.
local function muteRunning(character: Model)
	local function check(d: Instance)
		if d:IsA("Sound") and d.Name == "Running" then
			d.Volume = 0
			d:GetPropertyChangedSignal("Volume"):Connect(function()
				if d.Volume ~= 0 then
					d.Volume = 0
				end
			end)
		end
	end
	for _, d in character:GetDescendants() do
		check(d)
	end
	character.DescendantAdded:Connect(check)
end

local function watchPlayer(p: Player)
	if p.Character then
		muteRunning(p.Character)
	end
	p.CharacterAdded:Connect(muteRunning)
end

local function stanceOf(model: Model): Types.Stance
	if model == player.Character then
		return localStance()
	end
	-- Optional: the server may mirror stance as an attribute for other clients.
	local attr = model:GetAttribute("Stance")
	if attr == "crouch" or attr == "prone" then
		return attr :: Types.Stance
	end
	return "stand"
end

local function stepVolume(stance: Types.Stance, sprinting: boolean): number?
	local kind = Stance.noiseKind(stance, sprinting)
	if kind == nil then
		return nil
	end
	local loud = Perception.LOUDNESS[kind] or Perception.LOUDNESS.walk
	return math.clamp(math.sqrt(loud / Perception.LOUDNESS.walk), 0.2, 1.5)
end

local function updateWalker(model: Model, from: Vector3)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid == nil or root == nil or humanoid.Health <= 0 then
		walkers[model] = nil
		return
	end
	local w = walkers[model]
	if w == nil then
		local fresh: Walker = { last = nil, travelled = 0 }
		w = fresh
		walkers[model] = fresh
	end
	local position = root.Position
	local last = w.last
	w.last = position
	if last == nil or (position - from).Magnitude > FOOTSTEP_RANGE then
		return
	end
	local material = humanoid.FloorMaterial
	if material == Enum.Material.Air then
		return
	end
	local moved = Vector3.new(position.X - last.X, 0, position.Z - last.Z).Magnitude
	if moved > 4 then
		return -- teleported or respawned
	end
	w.travelled += moved
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local sprinting = speed > SPRINT_SPEED
	local stance = stanceOf(model)
	local stride = GunFeel.stride(stance, sprinting)
	if w.travelled >= stride then
		w.travelled = 0
		local volume = stepVolume(stance, sprinting)
		if volume ~= nil then
			local foot = position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
			local isLocal = model == player.Character
			Audio.play3d(SoundBank.footstepKey(material.Name), foot, {
				volume = volume * (if isLocal then 0.7 else 1),
				muffled = not isLocal and Audio.occluded(foot),
			})
		end
	end
end

function Audio.start(getLocalStance: () -> Types.Stance)
	localStance = getLocalStance
	for _, p in Players:GetPlayers() do
		watchPlayer(p)
	end
	Players.PlayerAdded:Connect(watchPlayer)

	RunService.Heartbeat:Connect(function()
		local from = listener()
		local seen: { [Model]: boolean } = {}
		for _, p in Players:GetPlayers() do
			local c = p.Character
			if c then
				seen[c] = true
				updateWalker(c, from)
			end
		end
		local npcs = Workspace:FindFirstChild("NPCs")
		if npcs then
			for _, c in npcs:GetChildren() do
				if c:IsA("Model") then
					seen[c] = true
					updateWalker(c, from)
				end
			end
		end
		for model in walkers do
			if not seen[model] then
				walkers[model] = nil
			end
		end
	end)
end

return Audio
