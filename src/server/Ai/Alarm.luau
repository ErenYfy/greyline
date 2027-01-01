--!strict
-- Whether a player has any idea that somebody is about to shoot at them. Who has
-- none gets the first round past them, also from those who waste none otherwise:
-- nobody dies without having heard a shot (Gunner, `unaware`).
local Players = game:GetService("Players")

local Alarm = {}

local WARNED = 10 -- seconds after rounds flew their way, or they shot themselves
local AHEAD = 0.5 -- cosine of how far to the side one still looks
local SHAPE = 22 -- studs at which one makes out somebody without a light in the dark

local since: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

function Alarm.mark(who: Model, now: number)
	since[who] = now
end

-- `lit`: whether the one with the gun carries a light that is on.
function Alarm.unaware(who: Model, from: Vector3, lit: boolean, now: number): boolean
	if now - (since[who] or -math.huge) < WARNED or Players:GetPlayerFromCharacter(who) == nil then
		return false
	end
	local root = who.PrimaryPart
	if root == nil then
		return false
	end
	local offset = (from - root.Position) * Vector3.new(1, 0, 1)
	if offset.Magnitude < 1 then
		return false
	end
	local looks = (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit:Dot(offset.Unit) > AHEAD
	return not looks or workspace:GetAttribute("Dark") == true and not lit and offset.Magnitude > SHAPE
end

return Alarm
