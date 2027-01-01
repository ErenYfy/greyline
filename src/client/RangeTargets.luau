--!strict
-- The range's papers, the screen that shows where you hit them, and its light
-- switch. Numbers and places: Hideout/Papers.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require("./Effects")
local Papers = require(ReplicatedStorage.Shared.Hideout.Papers)

type Hit = Papers.Hit
type Sheet = { part: Part, face: SurfaceGui, dots: { Frame } }

local RangeTargets = {}

local SHARP = 110 -- pixels in a stud of paper
local FINE = 260 -- and of the screen
local MOST = 60 -- holes a paper shows, then the oldest go
local HOLE = 0.055 -- studs
local PAPER, INK = Color3.fromRGB(214, 206, 184), Color3.fromRGB(26, 26, 26)
local GLOW, FAINT = Color3.fromRGB(214, 170, 92), Color3.fromRGB(150, 150, 142)

local folder: Folder? = nil
local sheets: { Sheet } = {}
local screen: { face: SurfaceGui, words: { TextLabel }, dots: { Frame }, rings: Frame }? = nil
local lever: Part? = nil
local built = 0 -- for which level
local group: Papers.Group? = nil

local function box(name: string, size: Vector3, at: CFrame, colour: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CastShadow = false, false, false
	part.Size, part.CFrame, part.Color, part.Material = size, at, colour, material
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Parent = folder
	return part
end

-- Everything here faces the one who shoots, who looks east.
local function face(part: Part, sharp: number, light: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Left
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = sharp
	gui.LightInfluence = light
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = part
	return gui
end

-- A round thing with its middle at x, y pixels.
local function round(
	parent: GuiObject | SurfaceGui,
	x: number,
	y: number,
	wide: number,
	colour: Color3
): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromOffset(x, y)
	frame.Size = UDim2.fromOffset(wide, wide)
	frame.BackgroundColor3 = colour
	frame.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	frame.Parent = parent
	return frame
end

-- The rings round x, y, `step` pixels each, the biggest first so the others lie on it.
local function rings(parent: GuiObject | SurfaceGui, x: number, y: number, step: number, dark: boolean)
	for i = Papers.RINGS, 1, -1 do
		local black = i <= Papers.BLACK
		local ring = round(
			parent,
			x,
			y,
			i * step * 2,
			if dark then Color3.fromRGB(20, 22, 22) elseif black then INK else PAPER
		)
		ring.ZIndex = Papers.RINGS - i + 1
		local line = Instance.new("UIStroke")
		line.Thickness = if dark then 1 else 1.5
		line.Color = if dark then Color3.fromRGB(92, 94, 88) elseif black then PAPER else INK
		line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		line.Parent = ring
	end
end

-- Head, neck and chest of a man, in studs from the middle of the paper: x, y, wide, tall.
local MAN = { { 0, 1.22, 0.62, 0.74 }, { 0, 0.85, 0.34, 0.4 }, { 0, -0.42, 1.68, 2.44 } }

local function man(gui: SurfaceGui, x: number, y: number)
	for i, it in MAN do
		local part = round(gui, x + it[1] * SHARP, y - it[2] * SHARP, 0, INK)
		part.Size = UDim2.fromOffset(it[3] * SHARP, it[4] * SHARP)
		if i == 3 then
			(part:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius = UDim.new(0.28, 0)
		end
	end
	for i = 8, 1, -1 do
		local ring = round(gui, x, y, i * Papers.RING * SHARP * 2, INK)
		ring.BackgroundTransparency = 1
		ring.ZIndex = 2
		local line = Instance.new("UIStroke")
		line.Thickness, line.Color = 1.5, PAPER
		line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		line.Parent = ring
	end
end

local function paper(at: Papers.Paper, index: number): Sheet
	local part = box(
		`Paper{index}`,
		Vector3.new(0.03, at.tall, Papers.WIDE),
		CFrame.new(at.x, at.high, at.z),
		PAPER,
		Enum.Material.Cardboard
	)
	local gui = face(part, SHARP, 1)
	local x, y = Papers.WIDE / 2 * SHARP, at.tall / 2 * SHARP
	if at.man then
		man(gui, x, y)
	else
		rings(gui, x, y, Papers.RING * SHARP, false)
	end
	return { part = part, face = gui, dots = {} }
end

local function makeScreen()
	local at = Papers.SCREEN
	local frame = CFrame.new(at.x, at.y, at.z) * CFrame.Angles(0, 0, -math.rad(at.lean))
	box(
		"ScreenCase",
		Vector3.new(0.16, at.tall + 0.14, at.wide + 0.14),
		frame * CFrame.new(0.06, 0, 0),
		Color3.fromRGB(46, 50, 48),
		Enum.Material.Metal
	)
	local glass = box(
		"Screen",
		Vector3.new(0.02, at.tall, at.wide),
		frame * CFrame.new(-0.03, 0, 0),
		Color3.fromRGB(12, 14, 14),
		Enum.Material.SmoothPlastic
	)
	local gui = face(glass, FINE, 0)
	gui.Brightness = 0.9
	local tall, wide = at.tall * FINE, at.wide * FINE
	local map = Instance.new("Frame")
	map.BackgroundTransparency = 1
	map.Size = UDim2.fromOffset(tall, tall)
	map.ClipsDescendants = true
	map.Parent = gui
	rings(map, tall / 2, tall / 2, tall * 0.47 / Papers.RINGS, true)
	local words: { TextLabel } = {}
	for i = 1, 4 do
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(tall + 12, tall * (0.12 + (i - 1) * 0.2))
		label.Size = UDim2.fromOffset(wide - tall - 16, tall * 0.18)
		label.Font = if i == 1 then Enum.Font.GothamBold else Enum.Font.Gotham
		label.TextSize = if i == 1 then 54 else 38
		label.TextColor3 = if i == 1 then GLOW else FAINT
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Text = ""
		label.Parent = gui
		words[i] = label
	end
	screen = { face = gui, words = words, dots = {}, rings = map }
end

local function makeSwitch()
	local at = Papers.SWITCH
	box(
		"RangeSwitch",
		Vector3.new(0.5, 0.75, 0.12),
		CFrame.new(at.x, at.y, at.z - 0.06),
		Color3.fromRGB(92, 98, 98),
		Enum.Material.Metal
	)
	lever = box(
		"RangeLever",
		Vector3.new(0.14, 0.34, 0.14),
		CFrame.new(at.x, at.y, at.z - 0.18),
		Color3.fromRGB(150, 44, 36),
		Enum.Material.SmoothPlastic
	)
end

local function show()
	local now = screen
	if now == nil then
		return
	end
	local words = Papers.words(group)
	for i, label in now.words do
		label.Text = words[i] or ""
	end
	for _, dot in now.dots do
		dot:Destroy()
	end
	table.clear(now.dots)
	local middle = Papers.SCREEN.tall * FINE / 2
	local step = middle * 2 * 0.47 / Papers.RINGS / Papers.RING
	local hits: { Hit } = if group then group.hits else {}
	for i = math.max(1, #hits - MOST + 1), #hits do
		local last = i == #hits
		local dot = round(
			now.rings,
			middle + hits[i].x * step,
			middle - hits[i].y * step,
			if last then 17 else 12,
			if last then GLOW else Color3.fromRGB(226, 226, 218)
		)
		dot.ZIndex = Papers.RINGS + (if last then 3 else 2)
		table.insert(now.dots, dot)
	end
end

-- Fresh papers, as with another gun.
function RangeTargets.clear()
	group = nil
	for _, sheet in sheets do
		for _, dot in sheet.dots do
			dot:Destroy()
		end
		table.clear(sheet.dots)
	end
	show()
end

local function landed(hit: RaycastResult): boolean
	for i, sheet in sheets do
		if hit.Instance == sheet.part then
			local at = sheet.part.CFrame:PointToObjectSpace(hit.Position)
			local spot = { x = at.Z, y = at.Y }
			local dot = round(
				sheet.face,
				(Papers.WIDE / 2 + spot.x) * SHARP,
				(sheet.part.Size.Y / 2 - spot.y) * SHARP,
				HOLE * SHARP,
				Color3.new(0, 0, 0)
			)
			dot.ZIndex = Papers.RINGS + 2
			local torn = Instance.new("UIStroke")
			torn.Color, torn.Thickness = Color3.fromRGB(236, 230, 212), 1
			torn.Parent = dot
			table.insert(sheet.dots, dot)
			if #sheet.dots > MOST then
				(table.remove(sheet.dots, 1) :: Frame):Destroy()
			end
			group = Papers.add(group, i, spot, os.clock())
			show()
			return true
		end
	end
	return false
end

-- Puts them up, for the range at this level. 0 takes them down.
function RangeTargets.build(level: number, parent: Instance?)
	if built ~= level then
		built = level
		if folder then
			folder:Destroy()
		end
		folder, screen, lever = nil, nil, nil
		sheets, group = {}, nil
		if level > 0 then
			local new = Instance.new("Folder")
			new.Name = "range_targets"
			folder = new
			for i, at in Papers.list do
				if level >= at.level then
					sheets[i] = paper(at, i)
				end
			end
			makeScreen()
			makeSwitch()
			show()
		end
	end
	if folder and folder.Parent ~= parent then
		folder.Parent = parent
	end
end

function RangeTargets.light(on: boolean)
	if lever then
		local at = Papers.SWITCH
		lever.CFrame = CFrame.new(at.x, at.y + (if on then 0.12 else -0.12), at.z - 0.18)
			* CFrame.Angles(math.rad(if on then 24 else -24), 0, 0)
	end
end

function RangeTargets.start()
	Effects.onLanded(landed)
end

return RangeTargets
