--!strict
-- Everything heard in the world goes through one group, so a bang close by can
-- take the hearing away and give it back slowly.
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hearing = require(ReplicatedStorage.Shared.Hearing)
local InventoryClient = require("./InventoryClient")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Ears = {}

local group = Instance.new("SoundGroup")
group.Name = "World"
group.Parent = SoundService
local muffler = Instance.new("EqualizerSoundEffect")
muffler.HighGain, muffler.MidGain, muffler.LowGain = 0, 0, 0
muffler.Enabled = false
muffler.Parent = group

Ears.group = group

local deaf, length = 0, 1 -- how bad it was, and how many seconds it lasts
local left = 0
local ringing: Sound? = nil
local base = 1 -- how loud the player wants the world
local hearing = 1 -- more with a headset on
local bangs = 1 -- less with a headset on

-- How a sound at `position` comes through what's on the ears.
function Ears.through(position: Vector3, volume: number, range: number): (number, number)
	local camera = workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - position).Magnitude else 0
	return Hearing.through(hearing, volume, range, distance)
end

-- `strength` 0 to 1. A weaker bang never cuts a worse one short.
function Ears.deafen(strength: number, seconds: number)
	strength, seconds = strength * bangs, seconds * bangs
	if seconds <= 0 or strength * seconds <= deaf * left then
		return
	end
	deaf, length, left = strength, seconds, seconds
	muffler.Enabled = true
	local tones = Sounds.either("hurt/ringing", "combat/ringing")
	if ringing == nil and #tones > 0 then
		local tone = Instance.new("Sound")
		tone.SoundId = tones[1]
		tone.Looped = true
		tone.Volume = 0
		tone.Parent = SoundService
		tone:Play()
		ringing = tone
	end
end

local REST, BACK = 10, 8 -- seconds after a shot, and until everything else is as loud as before
local fought = -math.huge

-- Somebody shot within hearing.
function Ears.fight()
	fought = os.clock()
end

-- 0 while there is shooting, 1 when it has been quiet for a while: whatever only
-- makes the place feel alive steps back behind a fight.
function Ears.calm(): number
	return math.clamp((os.clock() - fought - REST) / BACK, 0, 1)
end

function Ears.setVolume(volume: number)
	base = volume
	group.Volume = base -- a bang that is still ringing sets it again right away
end

function Ears.heal()
	left = 0
end

function Ears.start()
	InventoryClient.onChanged(function()
		local person = InventoryClient.person()
		hearing, bangs = Hearing.of(person), Hearing.bangs(person)
	end)
	RunService.Heartbeat:Connect(function(dt)
		if not muffler.Enabled then
			return
		end
		left = math.max(0, left - dt)
		local now = deaf * (left / length) ^ 0.7 -- slowly at first
		group.Volume = base * (1 - 0.85 * now)
		muffler.HighGain, muffler.MidGain = -60 * now, -22 * now
		if ringing then
			ringing.Volume = 0.5 * now * base
		end
		if left <= 0 then
			muffler.Enabled = false
			if ringing then
				ringing:Destroy()
				ringing = nil
			end
		end
	end)
end

return Ears
