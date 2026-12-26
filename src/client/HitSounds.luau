--!strict
-- What a bullet or a blade on someone sounds like. The server says what it hit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Net = require(ReplicatedStorage.Shared.Net)
local Sfx = require("./Sfx")

local HitSounds = {}

function HitSounds.start()
	Net.event("HitHeard").OnClientEvent:Connect(function(what: string, position: Vector3, _, own: boolean?)
		-- Your own hit has to come through your own shots.
		Sfx.at((HandSounds :: any)[what] or {}, position, if own then 1.8 else 0.9, if own then 500 else 160)
	end)
end

return HitSounds
