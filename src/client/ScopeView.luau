--!strict
-- The view through the scope of the gun in one's own hands (numbers and lines in
-- shared/View/Scopes). With the eye at it the gun itself isn't drawn.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Guns = require(ReplicatedStorage.Shared.Guns)
local Own = require("./Own")
local Reticle = require(ReplicatedStorage.Shared.View.Reticle)
local Scopes = require(ReplicatedStorage.Shared.View.Scopes)
local Vision = require("./Vision")
local VisionRules = require(ReplicatedStorage.Shared.Wear.Vision)

export type ScopeView = {
	step: (self: ScopeView, aim: number, now: number, gunFrame: CFrame, field: number) -> (),
	destroy: (self: ScopeView) -> (),
}
type Shade = { stroke: UIStroke, thick: number, seen: number }
type Line = { what: Frame, stroke: UIStroke?, thick: number, lit: boolean }

local ScopeView = {}
ScopeView.__index = ScopeView

local INK, GLOW = Color3.fromRGB(8, 8, 8), Color3.fromRGB(120, 22, 15) -- engraved lines by day, and lit from the side at night
local NIGHT = 0.35 -- share of daylight below which they are
local BEYOND = 3 -- screens; covers all of it however the gun jumps
local FINEST = 1.4 -- pixels
local STEP = 0.02
local FARTHEST = 0.3 -- of the screen's height from its middle

local function frame(parent: Instance, x: number, y: number, w: number, h: number, order: number): Frame
	local new = Instance.new("Frame")
	new.AnchorPoint = Vector2.new(0.5, 0.5)
	new.Position = UDim2.fromScale(0.5 + x / 2, 0.5 - y / 2)
	new.Size = UDim2.fromScale(w / 2, h / 2)
	new.BorderSizePixel = 0
	new.ZIndex = order
	new.Parent = parent
	return new
end

local function round(what: Frame)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = what
end

local function outline(what: Frame, colour: Color3): UIStroke
	what.BackgroundTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = colour
	stroke.Parent = what
	return stroke
end

-- Nil for a gun without one. `view` is everything of the gun and the arms.
function ScopeView.new(gun: Guns.Gun, view: Model): ScopeView?
	local look = if gun.sight then Scopes.get(gun.sight, gun.magnified) else nil
	if gun.sight == nil or look == nil then
		return nil
	end
	local gui = Own.screen("Scope", -20) -- under everything else
	gui.Enabled = false
	local picture = Instance.new("Frame") -- as large as the clear picture
	picture.Name = "Picture"
	picture.AnchorPoint = Vector2.new(0.5, 0.5)
	picture.BackgroundTransparency = 1
	picture.Parent = gui

	local lines: { Line } = {}
	local cross = Scopes.cross(look.style)
	for _, bar in cross.bars do
		local new = frame(picture, bar.x, bar.y, bar.w, bar.h, 1)
		new.Rotation = bar.turn or 0
		local least = Instance.new("UISizeConstraint")
		least.MinSize = Vector2.new(FINEST, FINEST)
		least.Parent = new
		table.insert(lines, { what = new, thick = 0, lit = bar.lit == true })
	end
	for _, spot in cross.spots do
		local new = frame(picture, spot.x, spot.y, spot.size, spot.size, 2)
		round(new)
		table.insert(lines, {
			what = new,
			stroke = if spot.ring then outline(new, INK) else nil,
			thick = spot.ring or 0,
			lit = spot.lit == true,
		})
	end

	local feet: { Frame } = {}
	for _, foot in Scopes.FOOT do
		local new = frame(picture, 0, -(foot.down + 1.5), foot.wide, 3, 3)
		new.BackgroundColor3 = Color3.fromRGB(15, 15, 16)
		table.insert(feet, new)
	end
	local shades: { Shade } = {}
	for _, edge in Scopes.edges(look.kind) do
		local new = frame(picture, 0, 0, edge.out * 2, edge.out * 2, 4)
		round(new)
		table.insert(shades, {
			stroke = outline(new, Color3.fromRGB(edge.tone, edge.tone, edge.tone + 1)),
			thick = edge.thick,
			seen = edge.seen,
		})
	end
	local outer = Scopes.outer(look.kind) * 2
	local around = frame(picture, 0, 0, outer, outer, 3)
	round(around)

	return setmetatable({
		gui = gui,
		picture = picture,
		look = look,
		lines = lines,
		feet = feet,
		shades = shades,
		around = outline(around, Color3.new(0, 0, 0)),
		gun = gun,
		view = view,
		device = VisionRules.sights[gun.sight] or (if gun.clip then VisionRules.sights[gun.clip] else nil),
		high = 0,
		seen = 0,
		dark = -1,
		night = nil :: boolean?,
		away = false,
		late = nil :: RBXScriptConnection?,
	}, ScopeView) :: any
end

local function hide(thing: Instance, away: boolean)
	if thing:IsA("BasePart") then
		thing.LocalTransparencyModifier = if away then 1 else 0
	end
end

-- The gun and the arms, all at once.
local function putAway(self: any, away: boolean)
	if self.away == away then
		return
	end
	self.away = away
	for _, thing in self.view:GetDescendants() do
		hide(thing, away)
	end
	if self.late then
		self.late:Disconnect()
		self.late = nil
	end
	if away then
		-- Sleeves that arrive meanwhile.
		self.late = self.view.DescendantAdded:Connect(function(thing: Instance)
			hide(thing, true)
		end)
	end
	Vision.look(if away then self.device else nil)
end

-- `aim` is how far the gun is up, `now` how much it magnifies, `gunFrame` the gun
-- seen from the eye, `field` how high the view is in degrees.
function ScopeView.step(self: any, aim: number, now: number, gunFrame: CFrame, field: number)
	local seen = Scopes.shown(aim)
	self.gui.Enabled = seen > 0
	putAway(self, seen > 0.5)
	if seen == 0 then
		self.seen = 0
		return
	end
	local size: Vector2 = self.gui.AbsoluteSize
	local look = self.look
	if size.Y ~= self.high then
		self.high = size.Y
		local across = size.Y * Scopes.WIDE[look.kind]
		self.picture.Size = UDim2.fromOffset(across, across)
		for _, shade in self.shades do
			shade.stroke.Thickness = shade.thick * across / 2 + 1 -- a little over the next one: no gaps
		end
		for _, line in self.lines do
			if line.stroke then
				line.stroke.Thickness = math.max(FINEST, line.thick * across / 2)
			end
		end
		self.around.Thickness = math.max(size.X, size.Y) * BEYOND
	end
	local x, y = Reticle.onScreen(self.gun, gunFrame, field)
	-- A hard kick would throw the picture off the screen of a strong scope.
	local far = math.sqrt(x * x + y * y)
	local hold = if far > FARTHEST then FARTHEST / far else 1
	self.picture.Position = UDim2.fromOffset(size.X / 2 + x * hold * size.Y, size.Y / 2 + y * hold * size.Y)

	local dark = Scopes.dark(now, self.device ~= nil)
	if math.abs(seen - self.seen) > STEP or seen ~= self.seen and seen == 1 then
		self.seen, self.dark = seen, -1
		for _, shade in self.shades do
			shade.stroke.Transparency = 1 - shade.seen * seen
		end
		for _, foot in self.feet do
			foot.BackgroundTransparency = 1 - seen
		end
		for _, line in self.lines do
			if line.stroke then
				line.stroke.Transparency = 1 - seen
			else
				line.what.BackgroundTransparency = 1 - seen
			end
		end
	end
	if math.abs(dark - self.dark) > STEP then
		self.dark = dark
		self.around.Transparency = 1 - dark * seen
	end
	local night = self.device ~= nil or VisionRules.daylight(Lighting.ClockTime) < NIGHT
	if night ~= self.night then
		self.night = night
		local colour = Color3.fromRGB(look.colour[1], look.colour[2], look.colour[3])
		for _, line in self.lines do
			local tone = if line.lit then colour elseif night then GLOW else INK
			if line.stroke then
				line.stroke.Color = tone
			else
				line.what.BackgroundColor3 = tone
			end
		end
	end
end

function ScopeView.destroy(self: any)
	putAway(self, false)
	self.gui:Destroy()
end

return ScopeView
