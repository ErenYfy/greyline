--!strict
-- Plays gun sounds. Shots rotate through several takes with a hint of pitch
-- change, and each plays out fully so automatic fire overlaps like it should.
-- With a shot goes what the houses, the room or the open country throw back.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Ears = require("./Ears")
local Echo = require("./Echo")
local Guns = require(ReplicatedStorage.Shared.Guns)
local Sounds = require(ReplicatedStorage.Shared.Guns.Sounds)
local Takes = require(ReplicatedStorage.Shared.Sounds)
local Surroundings = require(ReplicatedStorage.Shared.Surroundings)
local Walls = require("./Walls")

local GunSounds = {}

local SPEED_OF_SOUND = 1225 -- studs per second

local TAIL_GAP = 0.1 -- seconds; more often, automatic fire would only pile them up
local GEAR = 0.25 -- volume of the vest moving as the hand goes for a magazine
local LOOKED = 2 -- seconds a look around someone else's gun is good for
local MOVED = 12 -- studs

local turn = 0
local ownTail = 0
-- Where the last few shots of others were fired, so a burst looks around once.
type Spot = { position: Vector3, place: Surroundings.Tail, looked: number, played: number }
local spots: { Spot } = {}

local function play(
	takes: { string },
	volume: number,
	parent: Instance,
	range: number?,
	full: number?,
	from: Vector3?,
	into: number?,
	pitch: number?
)
	if #takes == 0 then
		return
	end
	turn += 1
	local sound = Instance.new("Sound")
	sound.SoundId = takes[turn % #takes + 1]
	sound.Volume = volume
	sound.PlaybackSpeed = (pitch or 1) * (1 + (math.random() - 0.5) * 0.04)
	if range then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = full or 12
		sound.RollOffMaxDistance = range
	end
	sound.SoundGroup = Ears.group
	if from then
		Walls.muffle(sound, from)
	end
	sound.Parent = parent
	sound.TimePosition = into or 0
	sound:Play()
	Debris:AddItem(sound, 6)
end

-- The player's own gun. `loud` is 1, or less with a silencer.
function GunSounds.shot(gun: Guns.Gun, loud: number)
	local sounds, volume = Sounds.fired(gun.sounds, loud)
	local pitch = Sounds.pitch(gun.id, sounds)
	play(sounds.shot, volume, SoundService, nil, nil, nil, nil, pitch)
	local now = os.clock()
	if now - ownTail >= TAIL_GAP then
		ownTail = now
		play(Sounds.tail(sounds, Echo.tail), volume, SoundService, nil, nil, nil, nil, pitch)
	end
end

-- `into`: seconds of the recording to leave out.
function GunSounds.handling(gun: Guns.Gun, name: Sounds.Handling, into: number?)
	play(Sounds.part(gun.sounds, name), 0.45, SoundService, nil, nil, nil, into, Sounds.weight(gun.id))
	if name == "magOut" or name == "magOutLoaded" or name == "open" then
		play(Takes.takes("guns/handling_soft/gear"), GEAR, SoundService)
	end
end

-- What a shot fired there comes back from, or nil when the last one still rings.
local function around(position: Vector3): Surroundings.Tail?
	local now = os.clock()
	for i = #spots, 1, -1 do
		local spot = spots[i]
		if now - spot.looked > LOOKED then
			table.remove(spots, i)
		elseif (spot.position - position).Magnitude < MOVED then
			if now - spot.played < TAIL_GAP then
				return nil
			end
			spot.played = now
			return spot.place
		end
	end
	local place = Echo.around(position)
	table.insert(spots, { position = position, place = place, looked = now, played = now })
	return place
end

-- Someone else's gun, arriving as late as real sound would.
function GunSounds.shotAt(gun: Guns.Gun, position: Vector3, loud: number)
	local sounds, volume, carries = Sounds.fired(gun.sounds, loud)
	local pitch = Sounds.pitch(gun.id, sounds)
	local camera = workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - position).Magnitude else 0
	if distance > carries then
		return
	end
	Ears.fight()
	task.delay(distance / SPEED_OF_SOUND, function()
		local spot = Instance.new("Attachment")
		spot.WorldPosition = position
		spot.Parent = workspace.Terrain
		local takes, full = Sounds.heard(sounds, distance)
		play(takes, volume, spot, carries, full, position, nil, pitch)
		local place = if takes == sounds.shot then around(position) else nil
		if place then
			play(Sounds.tail(sounds, place), volume, spot, carries, full, position, nil, pitch)
		end
		Debris:AddItem(spot, 6)
	end)
end

return GunSounds
