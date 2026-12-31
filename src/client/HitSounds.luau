--!strict
-- What a bullet or a blade on someone sounds like. The server says what it hit.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Hurt = require("./Hurt")
local Net = require(ReplicatedStorage.Shared.Net)
local Sfx = require("./Sfx")

local STAGGERS = 0.1 -- seconds after the hit

local HitSounds = {}

function HitSounds.start()
	Net.event("HitHeard").OnClientEvent:Connect(function(what: string, position: Vector3, _, own: boolean?)
		if Hurt.takes(what, position) then
			return -- it was you: you hear it from inside
		end
		-- Your own hit has to come through your own shots.
		local volume, reach = if own then 1.8 else 0.9, if own then 500 else 160
		Sfx.at((HandSounds :: any)[what] or {}, position, volume, reach)
		if what == "flesh" then
			-- Boots and kit of whoever is knocked off their balance.
			task.delay(STAGGERS, function()
				Sfx.at(HandSounds.stagger, position, 0.6 * volume, reach)
			end)
		end
	end)
end

return HitSounds
