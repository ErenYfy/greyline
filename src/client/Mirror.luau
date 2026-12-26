--!strict
-- A picture of yourself (client/Figure) for screens that lie over the game.
local Figure = require("./Figure")
local Set = require(game:GetService("ReplicatedStorage").Shared.Menu.Set)

export type Mirror = {
	frame: ViewportFrame,
	refresh: (self: Mirror) -> (), -- every frame while it is shown; it moves less often
}

-- It breathes slowly, and every move costs a whole new picture of all its gear:
-- this often is enough.
local EVERY = 1 / 20

local Mirror = {}
Mirror.__index = Mirror

-- From a little below the eyes, whole, with some air.
local SHOT: Set.Shot = { x = 0.5, top = 0.1, bottom = 0.98, field = 24, turn = 0, tip = -4 }

function Mirror.new(parent: Instance): Mirror
	local frame = Instance.new("ViewportFrame")
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(104, 110, 116)
	frame.LightColor = Color3.fromRGB(255, 236, 208)
	frame.LightDirection = Vector3.new(0.7, -0.9, -0.9)
	local camera = Instance.new("Camera")
	camera.FieldOfView = SHOT.field
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Parent = parent
	local figure = Figure.new(frame)
	return setmetatable(
		{ frame = frame, camera = camera, figure = figure, drawn = 0, size = Vector2.zero },
		Mirror
	) :: any
end

function Mirror.refresh(self: any)
	local now, size = os.clock(), self.frame.AbsoluteSize
	if now - self.drawn < EVERY and size == self.size then
		return
	end
	self.drawn, self.size = now, size
	self.camera.CFrame = Set.camera(SHOT, size.X / math.max(1, size.Y))
	self.figure:frame(now)
end

return Mirror
