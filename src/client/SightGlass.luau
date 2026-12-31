--!strict
-- Draws the lit mark in the sight of the gun in one's own hands. What it is and
-- where it stands is in shared/View/Reticle.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunModel = require(ReplicatedStorage.Shared.GunModel)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Reticle = require(ReplicatedStorage.Shared.View.Reticle)
local Scopes = require(ReplicatedStorage.Shared.View.Scopes)
local VisionRules = require(ReplicatedStorage.Shared.Wear.Vision)

export type SightGlass = {
	pane: Part,
	gui: SurfaceGui,
	mark: Frame,
	glass: Reticle.Glass,
	look: Reticle.Mark,
	gun: Guns.Gun,
	pixels: number, -- a stud on the glass
	size: number, -- what the mark was last drawn for
	step: (self: SightGlass, gunFrame: CFrame, world: CFrame, wide: number) -> (),
}

local SightGlass = {}
SightGlass.__index = SightGlass

local LENS: { [string]: boolean } = { Lens = true, Glass = true }
local CANVAS = 1000 -- pixels across the longer side
local BEFORE = 0.003 -- studs in front of the lens
-- How brightly it shines, at noon and in the dark. Any more by day and the red turns
-- pale, any more at night and it blinds.
local NOON, DARK = 2, 0.7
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

local function build(mark: Frame, look: Reticle.Mark, degree: number)
	mark:ClearAllChildren()
	local colour = Color3.fromRGB(look.colour[1], look.colour[2], look.colour[3])
	local function px(degrees: number): number
		return math.max(1, degrees * degree)
	end
	for _, line in look.lines do
		local frame = bar(mark, colour)
		frame.Position = UDim2.fromOffset(line.x * degree, -line.y * degree)
		frame.Size = UDim2.fromOffset(px(line.w), px(line.h))
	end
	if look.dot then
		local dot = bar(mark, colour)
		dot.Size = UDim2.fromOffset(px(look.dot), px(look.dot))
		round(dot)
	end
	if look.ring then
		local ring = bar(mark, colour)
		ring.BackgroundTransparency = 1
		ring.Size = UDim2.fromOffset(px(look.ring), px(look.ring))
		round(ring)
		local edge = Instance.new("UIStroke")
		edge.Color = colour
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
	for i, part in model.parts do
		if LENS[part.Name] then
			table.insert(boxes, { at = model.rest[i], size = part.Size })
			table.insert(ids, model.names[i])
		end
	end
	local glass, which = Reticle.through(gun, boxes)
	if glass == nil then
		return nil
	end
	local pane = Instance.new("Part")
	pane.Name = "SightGlass"
	pane.Anchored = true
	pane.CanCollide, pane.CanQuery, pane.CanTouch, pane.CastShadow = false, false, false, false
	pane.Transparency = 1
	pane.Size = Vector3.new(glass.wide, glass.high, 0.001)
	local pixels = CANVAS / math.max(glass.wide, glass.high)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(glass.wide * pixels, glass.high * pixels)
	gui.ClipsDescendants = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Active = false
	local look = Reticle.mark(gun.sight or ids[which])
	gui.LightInfluence = 0
	gui.Parent = pane
	local mark = Instance.new("Frame")
	mark.BackgroundTransparency = 1
	mark.Size = UDim2.fromOffset(0, 0)
	mark.Parent = gui
	pane.Parent = model.root
	return setmetatable({
		pane = pane,
		gui = gui,
		mark = mark,
		glass = glass,
		look = look,
		gun = gun,
		pixels = pixels,
		size = 0,
	}, SightGlass) :: any
end

-- `gunFrame` is the gun seen from the eye, `world` the same in the world. `wide`
-- is how much wider the view is than with the sight turned all the way: the mark
-- looks the same however far it is turned.
function SightGlass.step(self: any, gunFrame: CFrame, world: CFrame, wide: number)
	local glass: Reticle.Glass = self.glass
	self.pane.CFrame = world * CFrame.new(glass.at + Vector3.new(0, 0, BEFORE))
	self.gui.Brightness = DARK + (NOON - DARK) * VisionRules.daylight(Lighting.ClockTime)
	local at, away = Reticle.place(self.gun, glass, gunFrame)
	self.gui.Enabled = at ~= nil
	if at == nil then
		return
	end
	-- As large as it looks from here, whatever the distance to the glass.
	local degree = math.rad(1) * away * self.pixels * wide
	if math.abs(degree - self.size) > self.size * STEP then
		self.size = degree
		build(self.mark, self.look, degree)
	end
	self.mark.Position =
		UDim2.fromOffset((glass.wide / 2 + at.X) * self.pixels, (glass.high / 2 - at.Y) * self.pixels)
end

return SightGlass
