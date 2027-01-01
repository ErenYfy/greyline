--!strict
-- How the head and the bare arms go along with a move that needs no gun: the
-- arms trail behind a turn and bob with the steps, and the view leans into it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kneel = require(ReplicatedStorage.Shared.View.Kneel)
local Mover = require("./Mover")
local Sway = require(ReplicatedStorage.Shared.View.Sway)

local BACK = 12 -- per second the head comes back up when a move is over or broken off

export type Arms = {
	start: (self: Arms) -> (), -- before a new move
	step: (self: Arms, camera: Camera, dt: number, head: Vector3?, kneel: number?) -> CFrame,
	rest: (self: Arms, camera: Camera, dt: number) -> (),
	look: (self: Arms, camera: Camera) -> Vector3,
}

local LOW: { [string]: number } = { crouch = 0.6, prone = 1 }

type Hidden = { sway: Sway.Sway, nodded: number, kneel: Kneel.Kneel, bowed: number }

local Arms = {}
Arms.__index = Arms

function Arms.new(): Arms
	local self: Hidden = { sway = Sway.new(), nodded = 0, kneel = Kneel.new(), bowed = 0 }
	return (setmetatable(self, Arms) :: any) :: Arms
end

function Arms.start(self: any)
	self.sway = Sway.new()
end

-- Pitch stays in the camera from one frame to the next, so only the change is
-- added; the roll it forgets.
local function nod(me: Hidden, camera: Camera, pitch: number, roll: number)
	camera.CFrame *= CFrame.Angles(pitch - me.nodded, 0, 0) * CFrame.Angles(0, 0, roll)
	me.nodded = pitch
end

-- Down on one knee as far as `much`, and back. Returns how far the view is turned.
local function bow(me: Hidden, camera: Camera, much: number, dt: number): number
	local own = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1)) - me.nodded
	local turn, sinks = Kneel.step(me.kneel, much, own, LOW[Mover.stance()] or 0, dt)
	camera.CFrame += Vector3.new(0, -sinks, 0)
	me.bowed = turn
	return turn
end

-- Turns the view by `head` (radians: up, unused, roll), and further down with
-- `kneel`, 0 to 1. Returns where the arms are drawn from.
function Arms.step(self: any, camera: Camera, dt: number, head: Vector3?, kneel: number?): CFrame
	local me = self :: Hidden
	local sway =
		Sway.step(me.sway, camera.CFrame.Rotation, Mover.velocity, Mover.grounded, 0, 0, dt, 1, Mover.tread())
	local turn = head or Vector3.zero
	nod(me, camera, turn.X + bow(me, camera, kneel or 0, dt), turn.Z)
	return camera.CFrame * sway
end

-- Every frame without a move, so the head finds back.
function Arms.rest(self: any, camera: Camera, dt: number)
	local me = self :: Hidden
	if me.nodded ~= 0 or me.kneel.at ~= 0 then
		local rest = me.nodded - me.bowed
		rest = if math.abs(rest) < 1e-4 then 0 else rest * math.exp(-dt * BACK)
		nod(me, camera, rest + bow(me, camera, 0, dt), 0)
	end
end

-- Where they look apart from the move, so a throw goes where it was aimed.
function Arms.look(self: any, camera: Camera): Vector3
	return (camera.CFrame * CFrame.Angles(-(self :: Hidden).nodded, 0, 0)).LookVector
end

return Arms
