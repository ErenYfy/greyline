--!strict
-- What a bullet or a blade on someone sounds like. The server says what it hit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Net = require(ReplicatedStorage.Shared.Net)
local Sfx = require("./Sfx")

local HitSounds = {}

function HitSounds.start()
	Net.event("HitHeard").OnClientEvent:Connect(function(what: string, position: Vector3)
		Sfx.at((HandSounds :: any)[what] or {}, position, 0.9, 160)
	end)
end

return HitSounds
