--!strict
-- A picture of yourself (client/Figure) for screens that lie over the game.
local Figure = require("./Figure")
local Set = require(game:GetService("ReplicatedStorage").Shared.Menu.Set)

export type Mirror = {
	frame: ViewportFrame,
	refresh: (self: Mirror) -> (), -- every frame while it is shown
}

local Mirror = {}
Mirror.__index = Mirror

-- From a little below the eyes, whole, with room above for the gun.
local SHOT: Set.Shot = { x = 0.52, top = 0.28, bottom = 0.98, field = 24, turn = 0, tip = -4 }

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
	return setmetatable({ frame = frame, camera = camera, figure = figure }, Mirror) :: any
end

function Mirror.refresh(self: any)
	local size = self.frame.AbsoluteSize
	self.camera.CFrame = Set.camera(SHOT, size.X / math.max(1, size.Y))
	self.figure:frame(os.clock())
end

return Mirror
