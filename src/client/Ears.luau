--!strict
-- Everything heard in the world goes through one group, so a bang close by can
-- take the hearing away and give it back slowly.
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local HandSounds = require(game:GetService("ReplicatedStorage").Shared.HandSounds)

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

-- `strength` 0 to 1. A weaker bang never cuts a worse one short.
function Ears.deafen(strength: number, seconds: number)
	if seconds <= 0 or strength * seconds <= deaf * left then
		return
	end
	deaf, length, left = strength, seconds, seconds
	muffler.Enabled = true
	if ringing == nil and #HandSounds.ringing > 0 then
		local tone = Instance.new("Sound")
		tone.SoundId = HandSounds.ringing[1]
		tone.Looped = true
		tone.Volume = 0
		tone.Parent = SoundService
		tone:Play()
		ringing = tone
	end
end

function Ears.heal()
	left = 0
end

function Ears.start()
	RunService.Heartbeat:Connect(function(dt)
		if not muffler.Enabled then
			return
		end
		left = math.max(0, left - dt)
		local now = deaf * (left / length)
		group.Volume = 1 - 0.85 * now
		muffler.HighGain, muffler.MidGain = -60 * now, -22 * now
		if ringing then
			ringing.Volume = 0.5 * now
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
