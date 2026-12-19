--!strict
-- Sight pictures drawn on screen while aiming through an optic. The weapon's
-- aim point is aligned with the screen centre, so the reticle sits there too.
--   red dot / holo (magnification 1): a small reticle at the centre once aimed
--   magnified optics: a round, clear sight picture with its reticle inside a
--     black tube ring; past the tube the world stays visible, dimmed. The
--     viewmodel is hidden while the scope picture is up.
-- No image assets: everything is Frames, UICorner and UIStroke.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Theme = require(ReplicatedStorage.Client.Theme)
local Types = require(ReplicatedStorage.Shared.Types)

local Optics = {}

local RED = Color3.fromRGB(235, 52, 40)
local BLACK = Color3.fromRGB(0, 0, 0)

local root: Frame
local dotReticle: Frame
local holoReticle: Frame
local chevronReticle: Frame
local scope: Frame
local scopeCircle: Frame
local surround: UIStroke
local tubeRing: UIStroke
local SURROUND_TRANSPARENCY = 0.5
local SCOPE_FROM = 0.55
-- The old full-screen scope picture (black tube ring); off since the reticle
-- moved onto the scope glass.
local SCOPE_PICTURE = false
local VIGNETTE_ALPHA = 0.3
local vignetteEdges: { Frame } = {}
local vignetteTransparency = 1

-- Edge darkening, 1 = invisible.
local function setVignette(transparency: number)
	if math.abs(transparency - vignetteTransparency) < 0.01 then
		return
	end
	vignetteTransparency = transparency
	for _, e in vignetteEdges do
		e.BackgroundTransparency = transparency
		e.Visible = transparency < 0.99
	end
end
local scopeReticles: { [string]: Frame } = {}
local scopeActive = false

local function frame(props: Theme.Props): Frame
	props.BorderSizePixel = 0
	return Theme.make("Frame", props) :: Frame
end

local function centred(size: UDim2, parent: Instance, color: Color3?, transparency: number?): Frame
	return frame({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = size,
		BackgroundColor3 = color or RED,
		BackgroundTransparency = transparency or 0,
		Parent = parent,
	})
end

local function round(f: Frame)
	Theme.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
end

local function glow(f: Frame)
	Theme.make("UIStroke", {
		Color = RED,
		Transparency = 0.6,
		Thickness = 1.5,
		Parent = f,
	})
end

-- A small chevron (^) from two rotated bars.
local function chevron(parent: Instance, color: Color3, size: number): Frame
	local holder = centred(UDim2.fromOffset(size, size), parent, color, 1)
	for _, side in { -1, 1 } do
		frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, side * size * 0.17, 0.5, size * 0.17),
			Size = UDim2.fromOffset(2, size * 0.5),
			Rotation = side * 35,
			BackgroundColor3 = color,
			Parent = holder,
		})
	end
	return holder
end

function Optics.mount(gui: ScreenGui)
	root = frame({
		Name = "Optics",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	})

	dotReticle = centred(UDim2.fromOffset(4, 4), root)
	round(dotReticle)
	glow(dotReticle)
	dotReticle.Visible = false

	holoReticle = centred(UDim2.fromOffset(34, 34), root, RED, 1)
	round(holoReticle)
	Theme.make("UIStroke", { Color = RED, Thickness = 1.5, Transparency = 0.1, Parent = holoReticle })
	local holoDot = centred(UDim2.fromOffset(3, 3), holoReticle)
	round(holoDot)
	glow(holoDot)
	for _, angle in { 0, 90, 180, 270 } do
		local rad = math.rad(angle)
		frame({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.cos(rad) * 22, 0.5, math.sin(rad) * 22),
			Size = if angle % 180 == 0 then UDim2.fromOffset(6, 1.5) else UDim2.fromOffset(1.5, 6),
			BackgroundColor3 = RED,
			Parent = holoReticle,
		})
	end
	holoReticle.Visible = false

	chevronReticle = chevron(root, RED, 18)
	chevronReticle.Visible = false

	-- ADS vignette: four edge strips fading towards the centre.
	for _, spec in
		{
			{ UDim2.fromScale(0, 0), UDim2.fromScale(0.22, 1), 0 },
			{ UDim2.fromScale(0.78, 0), UDim2.fromScale(0.22, 1), 180 },
			{ UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.25), 90 },
			{ UDim2.fromScale(0, 0.75), UDim2.fromScale(1, 0.25), 270 },
		} :: { { any } }
	do
		local e = frame({
			Position = spec[1] :: UDim2,
			Size = spec[2] :: UDim2,
			BackgroundColor3 = BLACK,
			BackgroundTransparency = 1,
			Visible = false,
			Parent = root,
		})
		Theme.make("UIGradient", {
			Rotation = spec[3] :: number,
			Transparency = NumberSequence.new(0, 1),
			Parent = e,
		})
		table.insert(vignetteEdges, e)
	end

	-- Scope: a round window in a black surround.
	scope = frame({
		Name = "Scope",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = root,
	})
	scopeCircle = centred(UDim2.fromOffset(400, 400), scope, BLACK, 1)
	round(scopeCircle)
	-- Past the scope tube the other eye still sees the world, dimmed: one big
	-- stroke grows outward from the circle over the rest of the screen.
	surround = Theme.make("UIStroke", {
		Color = BLACK,
		Thickness = 2000,
		Transparency = SURROUND_TRANSPARENCY,
		Parent = scopeCircle,
	}) :: UIStroke
	-- The tube wall: a solid black ring just outside the glass.
	local tube = centred(UDim2.fromScale(1, 1), scopeCircle, BLACK, 1)
	round(tube)
	tubeRing = Theme.make("UIStroke", { Color = BLACK, Thickness = 40, Parent = tube }) :: UIStroke
	-- Soft inner edge.
	local inner = centred(UDim2.fromScale(1, 1), scopeCircle, BLACK, 1)
	round(inner)
	Theme.make("UIStroke", {
		Color = BLACK,
		Thickness = 14,
		Transparency = 0.45,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = inner,
	})

	-- Scope reticles.
	local mil = centred(UDim2.fromScale(1, 1), scopeCircle, BLACK, 1)
	centred(UDim2.new(1, 0, 0, 1), mil, BLACK, 0)
	centred(UDim2.new(0, 1, 1, 0), mil, BLACK, 0)
	-- Thick posts towards the edge.
	for _, spec in
		{
			{ UDim2.fromScale(0.5, 0), UDim2.new(0, 4, 0.36, 0), Vector2.new(0.5, 0) },
			{ UDim2.fromScale(0.5, 1), UDim2.new(0, 4, 0.36, 0), Vector2.new(0.5, 1) },
			{ UDim2.fromScale(0, 0.5), UDim2.new(0.36, 0, 0, 4), Vector2.new(0, 0.5) },
			{ UDim2.fromScale(1, 0.5), UDim2.new(0.36, 0, 0, 4), Vector2.new(1, 0.5) },
		} :: { { any } }
	do
		frame({
			Position = spec[1] :: UDim2,
			Size = spec[2] :: UDim2,
			AnchorPoint = spec[3] :: Vector2,
			BackgroundColor3 = BLACK,
			Parent = mil,
		})
	end
	-- Mil dots on the thin lines.
	for i = -4, 4 do
		if i ~= 0 then
			for _, horizontal in { true, false } do
				local d = frame({
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = if horizontal
						then UDim2.fromScale(0.5 + i * 0.033, 0.5)
						else UDim2.fromScale(0.5, 0.5 + i * 0.033),
					Size = UDim2.fromOffset(4, 4),
					BackgroundColor3 = BLACK,
					Parent = mil,
				})
				round(d)
			end
		end
	end
	scopeReticles.mil = mil

	local chev = centred(UDim2.fromScale(1, 1), scopeCircle, BLACK, 1)
	chevron(chev, RED, 22)
	centred(UDim2.new(0.42, 0, 0, 2), chev, BLACK, 0).Position = UDim2.fromScale(0.5, 0.56)
	frame({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.53),
		Size = UDim2.new(0, 2, 0.47, 0),
		BackgroundColor3 = BLACK,
		Parent = chev,
	})
	scopeReticles.chevron = chev
end

local function layoutScope(magnification: number, open: number)
	local camera = Workspace.CurrentCamera
	local screen = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	-- Low magnification has a bigger eye box.
	local fraction = if magnification < 3 then 0.9 else if magnification < 6 then 0.82 else 0.76
	-- `open` (0..1) grows the window as the eye comes up to the scope.
	local d = math.floor(screen.Y * fraction * open)
	scopeCircle.Size = UDim2.fromOffset(d, d)
	surround.Thickness = math.max(screen.X, screen.Y)
	-- Black while the eye comes in, then the world past the tube shows dimmed.
	surround.Transparency = SURROUND_TRANSPARENCY * open
	tubeRing.Thickness = math.max(12, math.floor(screen.Y * fraction * 0.06))
end

-- Called every frame. Returns true while a magnified sight picture covers the
-- screen (the viewmodel should be hidden then).
function Optics.update(optic: Types.ModDef?, aimBlend: number, active: boolean): boolean
	local reticle: Types.Reticle? = if optic then optic.reticle else nil
	local magnification = if optic then optic.magnification or 1 else 1
	local magnified = optic ~= nil and magnification > 1
	local aimed = active and optic ~= nil and aimBlend > 0.85

	-- Magnified: the scope picture takes over from 55% of the aim blend, the
	-- black eyepiece closing the view first and the lens opening up after.
	-- Magnified sights are drawn on the scope's own glass now (Viewmodel); the
	-- full-screen scope picture stays off.
	local showScope = SCOPE_PICTURE and active and magnified and aimBlend > SCOPE_FROM
	if showScope ~= scopeActive then
		scopeActive = showScope
		scope.Visible = showScope
	end
	if showScope then
		local open = math.clamp((aimBlend - SCOPE_FROM) / (1 - SCOPE_FROM), 0, 1)
		layoutScope(magnification, open * open * (3 - 2 * open))
		local kind = if reticle == "chevron" then "chevron" else "mil"
		for name, r in scopeReticles do
			r.Visible = name == kind
		end
	end

	-- Soft dark edges while aiming down open sights and red dots.
	local edge = if active and not showScope then aimBlend else 0
	local strength = if magnified then (if magnification >= 6 then 0.7 else 0.5) else VIGNETTE_ALPHA
	setVignette(1 - strength * edge)

	local red = aimed and not magnified
	dotReticle.Visible = red and (reticle == "dot" or reticle == nil)
	holoReticle.Visible = red and reticle == "holo"
	chevronReticle.Visible = red and reticle == "chevron"
	return showScope
end

function Optics.hide()
	setVignette(1)
	scopeActive = false
	scope.Visible = false
	dotReticle.Visible = false
	holoReticle.Visible = false
	chevronReticle.Visible = false
end

return Optics
