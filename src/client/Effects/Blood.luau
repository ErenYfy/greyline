--!strict
-- What a hit on someone looks like. The server says who was hit and whether
-- armor stopped it. Kept light on purpose, for Roblox's age rating: a short puff
-- and a few small drops that fade. No splashes on walls, no pools, no wounds,
-- nothing on people or on the screen (docs/RATING.md).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Marks = require("./Marks")
local Net = require(ReplicatedStorage.Shared.Net)
local Pool = require("./Pool")

local Blood = {}

local SELF = 4 -- studs from the eye: the player's own jacket would hide the view
local FLOOR = 8 -- studs below a hit where drops still land
local SIZE = 0.6 -- studs across
local STAYS = 8 -- seconds until the drops are gone
local APART = 3 -- studs between two places with drops, so that they never add up

local fresh: { { at: Vector3, till: number } } = {}

local function drops(from: Vector3)
	-- Only the world: nobody wears drops that would hang in the air later.
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local hit = workspace:Raycast(from, Vector3.new(0, -FLOOR, 0), params)
	if hit == nil then
		return
	end
	local now = os.clock()
	for i = #fresh, 1, -1 do
		if fresh[i].till < now then
			table.remove(fresh, i)
		elseif (fresh[i].at - hit.Position).Magnitude < APART then
			return
		end
	end
	table.insert(fresh, { at = hit.Position, till = now + STAYS })
	Marks.add("blood_drops", hit, SIZE, params, STAYS)
end

local function struck(what: string, position: Vector3, direction: Vector3?)
	if Pool.lost(position) then
		return
	end
	local way = if direction and direction.Magnitude > 0.1 then direction.Unit else Vector3.yAxis
	local side = if math.abs(way.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	local towards = CFrame.lookAt(position, position - way, side)
	if what == "plate" or what == "helmet" then
		Pool.play(if what == "plate" then "armor" else "helmet", towards, 1)
		return
	end
	Pool.play("blood", towards, 0.7)
	local camera = workspace.CurrentCamera
	if camera and (camera.CFrame.Position - position).Magnitude > SELF then
		Pool.play("cloth", towards, 1)
	end
	drops(position + way * 0.5)
end

function Blood.start()
	Net.event("HitHeard").OnClientEvent:Connect(struck)
end

return Blood
