--!strict
-- A picture of yourself (client/Figure) for screens that lie over the game.
local Figure = require("./Figure")
local Set = require(game:GetService("ReplicatedStorage").Shared.Menu.Set)
local Warm = require("./Warm")

export type Mirror = {
	frame: ViewportFrame,
	refresh: (self: Mirror) -> (), -- every frame while it is shown
	rest: (self: Mirror) -> (), -- and while it isn't
}

-- It stands still: every move would cost a whole new picture of all its gear,
-- and that made the frames of the raid uneven. So it's only drawn when it has
-- something else on, and this often somebody looks whether it has.
local EVERY = 0.15
local SELDOM = 1 -- while nobody can see it
local STILL = 0 -- the moment of its breath it's drawn in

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

-- Nobody can see it, but it is still drawn: Roblox lets go of the pictures of
-- clothes that aren't, and then they were bare for a second at every opening.
function Mirror.rest(self: any)
	self.frame.ImageTransparency = Warm.CLEAR
	self.frame.Visible = true
	if os.clock() - self.drawn > SELDOM then
		self:look()
	end
end

function Mirror.refresh(self: any)
	self.frame.ImageTransparency = 0
	self:look()
end

function Mirror.look(self: any)
	local now, size = os.clock(), self.frame.AbsoluteSize
	if now - self.drawn < EVERY and size == self.size then
		return
	end
	self.drawn = now
	if size == self.size and not self.figure:changed() then
		return
	end
	self.size = size
	self.camera.CFrame = Set.camera(SHOT, size.X / math.max(1, size.Y))
	self.figure:frame(STILL)
end

return Mirror
