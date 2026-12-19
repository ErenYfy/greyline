--!strict
-- Hand props for item use (UseAnim.Prop), built from blocks and cylinders in
-- code: bandage roll, tourniquet strap, splint board, injector pen, pill
-- bottle, medkit box, surgery kit, can, bottle, carton, ration pack, bar.
-- The model's PrimaryPart is the piece the hand holds; the prop's own frame
-- has -Z along the fingers and +Y on the back of the hand, like the hand
-- frames Viewmodel.newArms returns.

local UseAnim = require(game:GetService("ReplicatedStorage").Shared.UseAnim)

local UseProps = {}

local BLOCK = Enum.PartType.Block
local CYLINDER = Enum.PartType.Cylinder
-- Cylinders run along their X axis; these turn them upright or lengthwise.
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local ALONG = CFrame.Angles(0, math.rad(90), 0)

type PieceSpec = {
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	offset: CFrame?, -- relative to the first piece
	transparency: number?,
}

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local WHITE = c(226, 222, 210)
local OLIVE = c(84, 90, 62)
local DARK = c(34, 35, 33)
local METAL = c(150, 152, 150)
local RED = c(160, 38, 32)

local SPECS: { [UseAnim.Prop]: { PieceSpec } } = {
	bandageRoll = {
		{
			name = "Roll",
			size = Vector3.new(0.32, 0.36, 0.36),
			color = WHITE,
			material = Enum.Material.Fabric,
			shape = CYLINDER,
		},
		{
			name = "Tail",
			size = Vector3.new(0.28, 0.02, 0.45),
			color = WHITE,
			material = Enum.Material.Fabric,
			offset = CFrame.new(0, -0.17, 0.2),
		},
	},
	tourniquetStrap = {
		{
			name = "Strap",
			size = Vector3.new(0.14, 0.04, 0.9),
			color = DARK,
			material = Enum.Material.Fabric,
		},
		{
			name = "Windlass",
			size = Vector3.new(0.34, 0.06, 0.06),
			color = DARK,
			shape = CYLINDER,
			offset = CFrame.new(0, 0.05, -0.1),
		},
		{
			name = "Tab",
			size = Vector3.new(0.1, 0.05, 0.12),
			color = RED,
			offset = CFrame.new(0, 0.02, 0.42),
		},
	},
	splintBoard = {
		{
			name = "Board",
			size = Vector3.new(0.9, 0.06, 0.24),
			color = c(196, 120, 52),
			material = Enum.Material.SmoothPlastic,
			offset = nil,
		},
		{
			name = "Strap",
			size = Vector3.new(0.06, 0.08, 0.26),
			color = DARK,
			offset = CFrame.new(0.25, 0, 0),
		},
	},
	injectorPen = {
		{ name = "Pen", size = Vector3.new(0.5, 0.11, 0.11), color = c(178, 160, 60), shape = CYLINDER },
		{
			name = "Cap",
			size = Vector3.new(0.08, 0.12, 0.12),
			color = c(214, 110, 40),
			shape = CYLINDER,
			offset = CFrame.new(-0.28, 0, 0),
		},
	},
	pillBottle = {
		{
			name = "Bottle",
			size = Vector3.new(0.28, 0.17, 0.17),
			color = c(196, 120, 50),
			shape = CYLINDER,
			transparency = 0.15,
		},
		{
			name = "Lid",
			size = Vector3.new(0.06, 0.18, 0.18),
			color = WHITE,
			shape = CYLINDER,
			offset = CFrame.new(0.17, 0, 0),
		},
	},
	medkitBox = {
		{
			name = "Box",
			size = Vector3.new(0.6, 0.3, 0.4),
			color = c(120, 40, 34),
			material = Enum.Material.Fabric,
		},
		{
			name = "CrossA",
			size = Vector3.new(0.22, 0.01, 0.07),
			color = WHITE,
			offset = CFrame.new(0, 0.155, 0),
		},
		{
			name = "CrossB",
			size = Vector3.new(0.07, 0.01, 0.22),
			color = WHITE,
			offset = CFrame.new(0, 0.155, 0),
		},
	},
	surgeryKit = {
		{
			name = "Case",
			size = Vector3.new(0.7, 0.16, 0.45),
			color = OLIVE,
			material = Enum.Material.Fabric,
		},
		{
			name = "Zip",
			size = Vector3.new(0.72, 0.02, 0.03),
			color = DARK,
			offset = CFrame.new(0, 0.08, 0.21),
		},
		{
			name = "Tool",
			size = Vector3.new(0.3, 0.02, 0.03),
			color = METAL,
			material = Enum.Material.Metal,
			offset = CFrame.new(0.05, 0.1, -0.05),
		},
	},
	can = {
		{
			name = "Can",
			size = Vector3.new(0.38, 0.24, 0.24),
			color = METAL,
			material = Enum.Material.Metal,
			shape = CYLINDER,
		},
		{ name = "Label", size = Vector3.new(0.22, 0.245, 0.245), color = c(150, 60, 40), shape = CYLINDER },
	},
	bottle = {
		{
			name = "Bottle",
			size = Vector3.new(0.55, 0.2, 0.2),
			color = c(150, 190, 210),
			material = Enum.Material.Glass,
			shape = CYLINDER,
			transparency = 0.35,
		},
		{
			name = "Cap",
			size = Vector3.new(0.06, 0.09, 0.09),
			color = c(40, 80, 150),
			shape = CYLINDER,
			offset = CFrame.new(0.3, 0, 0),
		},
	},
	carton = {
		{ name = "Carton", size = Vector3.new(0.22, 0.42, 0.22), color = c(210, 190, 70) },
		{
			name = "Top",
			size = Vector3.new(0.22, 0.06, 0.12),
			color = c(90, 150, 60),
			offset = CFrame.new(0, 0.24, 0),
		},
	},
	ration = {
		{
			name = "Pack",
			size = Vector3.new(0.45, 0.14, 0.3),
			color = c(150, 132, 92),
			material = Enum.Material.Fabric,
		},
		{
			name = "Seal",
			size = Vector3.new(0.47, 0.03, 0.06),
			color = c(110, 96, 66),
			offset = CFrame.new(0, 0, -0.13),
		},
	},
	bar = {
		{ name = "Bar", size = Vector3.new(0.12, 0.06, 0.36), color = c(70, 44, 32) },
		{
			name = "Wrapper",
			size = Vector3.new(0.125, 0.065, 0.2),
			color = c(170, 40, 40),
			offset = CFrame.new(0, 0, 0.09),
		},
	},
}

-- How each prop sits in the hand frame: below the palm, a little forward.
local GRIP: { [UseAnim.Prop]: CFrame } = {
	bandageRoll = CFrame.new(0, -0.32, -0.12),
	tourniquetStrap = CFrame.new(0, -0.26, -0.2),
	splintBoard = CFrame.new(0.3, -0.26, -0.1) * CFrame.Angles(0, math.rad(80), 0),
	injectorPen = CFrame.new(0, -0.24, -0.1) * ALONG,
	pillBottle = CFrame.new(0, -0.3, -0.1) * UPRIGHT,
	medkitBox = CFrame.new(0.12, -0.4, -0.1),
	surgeryKit = CFrame.new(0.12, -0.32, -0.1),
	can = CFrame.new(0, -0.34, -0.1) * UPRIGHT,
	bottle = CFrame.new(0, -0.32, -0.1) * UPRIGHT,
	carton = CFrame.new(0, -0.3, -0.1),
	ration = CFrame.new(0, -0.28, -0.12),
	bar = CFrame.new(0, -0.24, -0.16),
}

-- R15 hand parts hang with the fingers along -Y and the back of the hand
-- outward; this turns the first-person hand frame onto them.
local THIRD_PERSON = CFrame.Angles(math.rad(-90), 0, 0)

export type Prop = {
	model: Model,
	root: BasePart,
	grip: CFrame,
}

function UseProps.build(name: UseAnim.Prop): Prop
	local model = Instance.new("Model")
	model.Name = "UseProp"
	local root: BasePart? = nil
	for _, spec in SPECS[name] do
		local p = Instance.new("Part")
		p.Name = spec.name
		p.Shape = spec.shape or BLOCK
		p.Size = spec.size
		p.Color = spec.color
		p.Material = spec.material or Enum.Material.SmoothPlastic
		p.Transparency = spec.transparency or 0
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Massless = true
		local base = root
		if base == nil then
			root = p
		else
			p.CFrame = base.CFrame * (spec.offset or CFrame.identity)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = base
			weld.Part1 = p
			weld.Parent = p
		end
		p.Parent = model
	end
	local r = root :: BasePart
	model.PrimaryPart = r
	return { model = model, root = r, grip = GRIP[name] }
end

-- First person: put the (anchored) prop in a hand frame from Viewmodel.Arms.
function UseProps.place(prop: Prop, hand: CFrame)
	prop.model:PivotTo(hand * prop.grip)
end

-- Third person: weld the prop to a character's R15 hand. Local only.
function UseProps.attach(prop: Prop, handPart: BasePart)
	prop.model:PivotTo(handPart.CFrame * THIRD_PERSON * prop.grip)
	for _, d in prop.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
		end
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handPart
	weld.Part1 = prop.root
	weld.Parent = prop.root
	prop.model.Parent = handPart.Parent
end

function UseProps.setVisible(prop: Prop, visible: boolean)
	for _, d in prop.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = if visible then 0 else 1
		end
	end
end

return UseProps
