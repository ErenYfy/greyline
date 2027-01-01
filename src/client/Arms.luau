--!strict
-- How the head and the bare arms go along with a move that needs no gun: the
-- arms trail behind a turn and bob with the steps, and the view leans into it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Mover = require("./Mover")
local Sway = require(ReplicatedStorage.Shared.View.Sway)

local BACK = 12 -- per second the head comes back up when a move is over or broken off

export type Arms = {
	start: (self: Arms) -> (), -- before a new move
	step: (self: Arms, camera: Camera, dt: number, head: Vector3?) -> CFrame,
	rest: (self: Arms, camera: Camera, dt: number) -> (),
	look: (self: Arms, camera: Camera) -> Vector3,
}

type Hidden = { sway: Sway.Sway, nodded: number }

local Arms = {}
Arms.__index = Arms

function Arms.new(): Arms
	local self: Hidden = { sway = Sway.new(), nodded = 0 }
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

-- Turns the view by `head` (radians: up, unused, roll). Returns where the arms
-- are drawn from.
function Arms.step(self: any, camera: Camera, dt: number, head: Vector3?): CFrame
	local me = self :: Hidden
	local sway =
		Sway.step(me.sway, camera.CFrame.Rotation, Mover.velocity, Mover.grounded, 0, 0, dt, 1, Mover.tread())
	local turn = head or Vector3.zero
	nod(me, camera, turn.X, turn.Z)
	return camera.CFrame * sway
end

-- Every frame without a move, so the head finds back.
function Arms.rest(self: any, camera: Camera, dt: number)
	local me = self :: Hidden
	if me.nodded ~= 0 then
		nod(me, camera, if math.abs(me.nodded) < 1e-4 then 0 else me.nodded * math.exp(-dt * BACK), 0)
	end
end

-- Where they look apart from the move, so a throw goes where it was aimed.
function Arms.look(self: any, camera: Camera): Vector3
	return (camera.CFrame * CFrame.Angles(-(self :: Hidden).nodded, 0, 0)).LookVector
end

return Arms
