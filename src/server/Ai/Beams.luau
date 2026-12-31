--!strict
-- Lights that people carry. An enemy's own light, and that of its friends, shows
-- them whoever stands in it. A player's light gives itself away by the spot it
-- makes, even around a corner.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Beam = require(ReplicatedStorage.Shared.Ai.Beam)
local Eyes = require("./Eyes")
local GunLamps = require(ReplicatedStorage.Shared.Guns.Lamps)

local Beams = {}

local OLD = 1.5 -- seconds until a light nobody reported again is out
local FRESH = 0.4 -- seconds the spot of a player's light is good for
local MUCH = 0.9 -- lit that well, more light makes no difference

type Carried = { from: Vector3, way: Vector3, wide: number, at: number }
type Spot = { place: Vector3?, at: number }

local carried: { [Model]: Carried } = setmetatable({}, { __mode = "k" }) :: any
local spots: { [Model]: Spot } = setmetatable({}, { __mode = "k" }) :: any

-- An enemy's light is on: from here, that way.
function Beams.shine(who: Model, from: Vector3, way: Vector3, wide: number, now: number)
	carried[who] = { from = from, way = way, wide = wide, at = now }
end

function Beams.out(who: Model)
	carried[who] = nil
end

-- 0 to 1: how brightly the lights of enemies fall on somebody.
function Beams.on(chest: Vector3, now: number): number
	local most = 0
	for who, light in carried do
		if now - light.at > OLD then
			carried[who] = nil -- or every fallen enemy is asked about for the rest of the raid
			continue
		end
		local gives = Beam.lights(chest - light.from, light.way, light.wide)
		if gives > most and Eyes.clear(light.from, chest) then
			most = gives
			if most > MUCH then
				break
			end
		end
	end
	return most
end

-- Where the light of a player falls, a little in front of the wall. Nil when it
-- is off or falls on nothing near.
function Beams.spot(who: Model, head: BasePart, root: BasePart, now: number): Vector3?
	if not GunLamps.on("light", who:GetAttribute("Lamps")) and who:GetAttribute("HeadLight") == nil then
		return nil
	end
	local spot = spots[who]
	if spot == nil or now - spot.at > FRESH then
		local pitch = who:GetAttribute("Pitch")
		local up = CFrame.Angles(math.rad(if type(pitch) == "number" then pitch else 0), 0, 0)
		local way = (root.CFrame * up).LookVector
		local place = Eyes.stop(head.Position, head.Position + way * Beam.REACH)
		spot = { at = now, place = if place then place - way else nil }
		spots[who] = spot
	end
	return (spot :: Spot).place
end

return Beams
