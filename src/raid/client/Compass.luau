--!strict
-- Compass strip, top centre. A row of ticks every 15 degrees with numbers,
-- cardinal letters every 45 (N in amber), and a small fixed centre tick.
-- The row slides with the camera's yaw every frame; the strip clips it.
-- Built from frames and labels only. North is world -Z.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HudStyle = require(script.Parent.HudStyle)

local Compass = {}

local SPAN = 150 -- degrees visible across the strip
local STEP = 15
local WIDTH = 0.4 -- of screen width
local HEIGHT = 30

local CARDINALS: { [number]: string } = {
	[0] = "N",
	[45] = "NE",
	[90] = "E",
	[135] = "SE",
	[180] = "S",
	[225] = "SW",
	[270] = "W",
	[315] = "NW",
}

local strip: Frame
local row: Frame
local readout: TextLabel
local centre: Frame
local connection: RBXScriptConnection? = nil
local lastHeading = 0

-- Clockwise degrees from north (-Z) for a look direction, in [0, 360).
function Compass.heading(look: Vector3): number?
	local x, z = look.X, look.Z
	if x * x + z * z < 1e-6 then
		return nil
	end
	return math.deg(math.atan2(x, -z)) % 360
end

function Compass.mount(gui: ScreenGui)
	strip = HudStyle.rect({
		Name = "Compass",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.new(WIDTH, 0, 0, HEIGHT),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = gui,
	})
	-- The row spans -180..540 degrees so any heading's visible window is inside it.
	row = HudStyle.rect({
		Name = "Row",
		Size = UDim2.fromScale(720 / SPAN, 1),
		BackgroundTransparency = 1,
		Parent = strip,
	})
	for deg = -180, 540, STEP do
		local bearing = deg % 360
		local cardinal = CARDINALS[bearing]
		local north = bearing == 0
		local x = (deg + 180) / 720
		HudStyle.rect({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(x, 0),
			Size = UDim2.fromOffset(1, if cardinal then 7 else 4),
			BackgroundColor3 = if north then HudStyle.North else HudStyle.White,
			BackgroundTransparency = if cardinal then HudStyle.Normal else HudStyle.Dim,
			Parent = row,
		})
		HudStyle.label(cardinal or tostring(bearing), if cardinal then 13 else 11, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(x, 0, 0, 9),
			Size = UDim2.fromOffset(32, 14),
			TextXAlignment = Enum.TextXAlignment.Center,
			FontFace = if cardinal then HudStyle.FontBold else HudStyle.Font,
			TextColor3 = if north then HudStyle.North else HudStyle.White,
			TextTransparency = if cardinal then HudStyle.Normal else HudStyle.Dim,
			Parent = row,
		})
	end

	-- Fixed centre tick under the strip and the exact bearing below it.
	centre = HudStyle.rect({
		Name = "CompassCentre",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14 + HEIGHT - 4),
		Size = UDim2.fromOffset(2, 6),
		BackgroundTransparency = HudStyle.Active,
		Parent = gui,
	})
	readout = HudStyle.label("000", 11, {
		Name = "CompassBearing",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14 + HEIGHT + 3),
		Size = UDim2.fromOffset(40, 12),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = HudStyle.Dim,
		Parent = gui,
	})

	connection = RunService.RenderStepped:Connect(Compass.update)
	Compass.update()
end

function Compass.update()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local heading = Compass.heading(camera.CFrame.LookVector) or lastHeading
	lastHeading = heading
	row.Position = UDim2.fromScale(0.5 - (heading + 180) / SPAN, 0)
	readout.Text = string.format("%03d", math.floor(heading + 0.5) % 360)
end

function Compass.setVisible(on: boolean)
	strip.Visible = on
	readout.Visible = on
	centre.Visible = on
end

function Compass.destroy()
	if connection ~= nil then
		connection:Disconnect()
		connection = nil
	end
	Compass.setVisible(false)
end

return Compass
