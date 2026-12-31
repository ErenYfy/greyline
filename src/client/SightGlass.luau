--!strict
-- Draws the lit mark in the sight of the gun in one's own hands. What it is and
-- where it stands is in shared/View/Reticle. It is drawn on the screen and not in
-- the world, where mist, light and the colours of the town turned its red pale.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunModel = require(ReplicatedStorage.Shared.GunModel)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Own = require("./Own")
local Reticle = require(ReplicatedStorage.Shared.View.Reticle)
local Scopes = require(ReplicatedStorage.Shared.View.Scopes)
local Vision = require("./Vision")
local VisionRules = require(ReplicatedStorage.Shared.Wear.Vision)

export type SightGlass = {
	step: (self: SightGlass, aim: number, gunFrame: CFrame, field: number) -> (),
	destroy: (self: SightGlass) -> (),
}

local SightGlass = {}
SightGlass.__index = SightGlass

local LENS: { [string]: boolean } = { Lens = true, Glass = true }
local POST = "SightFront" -- the gun's own front sight, where it doesn't fold away
local DARK = 0.35 -- how see-through at night, or it blinds
local HALO, FAINT = 2.6, 0.8 -- times as wide as the dot, and how see-through
local TUBE = Color3.fromRGB(215, 255, 205) -- a red light through night vision
local LEAST = 3 -- pixels
local CLEAR = 0.92 -- how see-through a lens is at least
local STEP = 0.02 -- drawn again when its size is off by this share

local function bar(parent: Instance, colour: Color3): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = colour
	frame.Parent = parent
	return frame
end

local function round(frame: Frame)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
end

-- `degree` is how many pixels one is.
local function build(mark: Frame, look: Reticle.Mark, degree: number, colour: Color3, clear: number)
	mark:ClearAllChildren()
	local function px(degrees: number): number
		return math.max(1, degrees * degree)
	end
	for _, line in look.lines do
		local frame = bar(mark, colour)
		frame.BackgroundTransparency = clear
		frame.Position = UDim2.fromOffset(line.x * degree, -line.y * degree)
		frame.Size = UDim2.fromOffset(px(line.w), px(line.h))
	end
	if look.dot then
		local wide = math.max(LEAST, px(look.dot))
		local halo = bar(mark, colour)
		halo.BackgroundTransparency = 1 - (1 - FAINT) * (1 - clear)
		halo.Size = UDim2.fromOffset(wide * HALO, wide * HALO)
		round(halo)
		local dot = bar(mark, colour)
		dot.BackgroundTransparency = clear
		dot.Size = UDim2.fromOffset(wide, wide)
		round(dot)
	end
	if look.ring then
		local ring = bar(mark, colour)
		ring.BackgroundTransparency = 1
		ring.Size = UDim2.fromOffset(px(look.ring), px(look.ring))
		round(ring)
		local edge = Instance.new("UIStroke")
		edge.Color = colour
		edge.Transparency = clear
		edge.Thickness = px(look.thick or 0.08)
		edge.Parent = ring
	end
end

-- Nil for a gun without glass to look through, or with a scope (client/ScopeView).
function SightGlass.new(gun: Guns.Gun, model: GunModel.GunModel): SightGlass?
	if gun.sight and Scopes.get(gun.sight, gun.magnified) then
		return nil
	end
	local boxes, ids = {}, {}
	local posts: { BasePart } = {}
	for i, part in model.parts do
		if LENS[part.Name] then
			table.insert(boxes, { at = model.rest[i], size = part.Size })
			table.insert(ids, model.names[i])
		elseif part.Name == POST then
			table.insert(posts, part)
		end
	end
	local glass, which = Reticle.through(gun, boxes)
	if glass == nil then
		return nil
	end
	-- A sight that is part of the gun came with a black lens.
	for _, part in model.parts do
		if gun.sight == nil and LENS[part.Name] then
			part.Transparency = math.max(part.Transparency, CLEAR)
		end
	end
	local gui = Own.screen("Dot", -21) -- under everything else
	gui.Enabled = false
	local window = Instance.new("Frame") -- nothing of it is seen beside the glass
	window.Name = "Glass"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.BackgroundTransparency = 1
	window.ClipsDescendants = true
	window.Parent = gui
	local mark = Instance.new("Frame")
	mark.Name = "Mark"
	mark.BackgroundTransparency = 1
	mark.Size = UDim2.fromOffset(0, 0)
	mark.Parent = window
	return setmetatable({
		gui = gui,
		window = window,
		mark = mark,
		posts = posts,
		glass = glass,
		look = Reticle.mark(gun.sight or ids[which]),
		gun = gun,
		size = 0, -- what the mark was last drawn for
		how = "",
		away = 0,
	}, SightGlass) :: any
end

-- `aim` is how far the gun is up, `gunFrame` the gun seen from the eye, `field`
-- how high the view is in degrees.
function SightGlass.step(self: any, aim: number, gunFrame: CFrame, field: number)
	-- The eye looks far ahead then, and a post right behind the dot would hide it.
	local away = Scopes.shown(aim)
	if away ~= self.away then
		self.away = away
		for _, post in self.posts do
			post.LocalTransparencyModifier = away
		end
	end
	local glass: Reticle.Glass = self.glass
	local seen = aim > 0.3 and Reticle.place(self.gun, glass, gunFrame) ~= nil
	self.gui.Enabled = seen
	if not seen then
		return
	end
	local size: Vector2 = self.gui.AbsoluteSize
	local x, y, wide, high = Reticle.window(glass, gunFrame, field)
	self.window.Position = UDim2.fromOffset(size.X / 2 + x * size.Y, size.Y / 2 + y * size.Y)
	self.window.Size = UDim2.fromOffset(2 * wide * size.Y, 2 * high * size.Y)
	local atX, atY = Reticle.onScreen(self.gun, gunFrame, field)
	self.mark.Position = UDim2.fromOffset((atX - x + wide) * size.Y, (atY - y + high) * size.Y)

	local degree = size.Y * math.rad(1) / (2 * math.tan(math.rad(field / 2)))
	local night = VisionRules.daylight(Lighting.ClockTime) < 0.35
	local how = if Vision.through() then "tube" elseif night then "night" else "day"
	if how ~= self.how or math.abs(degree - self.size) > self.size * STEP then
		self.size, self.how = degree, how
		local colour = self.look.colour
		build(
			self.mark,
			self.look,
			degree,
			if how == "tube" then TUBE else Color3.fromRGB(colour[1], colour[2], colour[3]),
			if how == "night" then DARK else 0
		)
	end
end

function SightGlass.destroy(self: any)
	self.gui:Destroy()
end

return SightGlass
