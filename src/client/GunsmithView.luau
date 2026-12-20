--!strict
-- The gunsmith's 3D gun: a ViewportFrame with the weapon seen from its left
-- side, drag to turn it (slowly), mouse wheel to zoom, and one round click
-- point per slot of its part tree, projected from the slot's spot on the model
-- (GunModel slotPoints) onto the screen every frame. Empty slots show a
-- crosshair ring, filled ones a ringed dot; the selected slot is drawn in the
-- accent colour. Clicking a point calls `onPick(path)`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local GunModel = require(script.Parent.GunModel)
local Theme = require(script.Parent.Theme)

export type Marker = { path: string, filled: boolean, label: string }

export type View = {
	root: Frame,
	-- Show a (new) gun. `reframe` resets the camera to fit it; otherwise the
	-- angle, zoom and framing stay (a preview swap shouldn't jump).
	show: (self: View, gun: GunModel.Gun?, markers: { Marker }, reframe: boolean) -> (),
	setSelected: (self: View, path: string?) -> (),
	-- Slot paths to tint as "this part fits here" (nil = clear).
	setHighlight: (self: View, paths: { [string]: boolean }?) -> (),
	markerAt: (self: View, position: Vector2) -> string?,
	setActive: (self: View, active: boolean) -> (),
}

local FOV = 30
local MARKER = 22
local TURN_RATE = 0.005 -- radians per pixel dragged
local MAX_PITCH = 0.7
local MIN_ZOOM, MAX_ZOOM = 0.3, 1.5

local GunsmithView = {}

local function ring(parent: Instance, size: number, color: Color3, fill: number, z: number): Frame
	local f = Theme.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Color3.fromRGB(12, 13, 15),
		BackgroundTransparency = fill,
		BorderSizePixel = 0,
		ZIndex = z,
		Parent = parent,
	}) :: Frame
	Theme.corner(f, size)
	Theme.stroke(f, color, 1.5)
	return f
end

function GunsmithView.new(parent: Instance, z: number, onPick: (path: string) -> ()): View
	local root = Theme.make("Frame", {
		Name = "GunView",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = z,
		Parent = parent,
	}) :: Frame
	local viewport = Theme.make("ViewportFrame", {
		Name = "Viewport",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(140, 142, 148),
		LightColor = Color3.fromRGB(255, 250, 240),
		LightDirection = Vector3.new(0.4, -1, -0.3),
		ZIndex = z,
		Parent = root,
	}) :: ViewportFrame
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	-- Catches drags and the wheel under the markers.
	local dragArea = Theme.make("TextButton", {
		Name = "DragArea",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = z + 1,
		Parent = root,
	}) :: TextButton
	local tip = Theme.label("", 12, {
		Name = "Tip",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 20),
		BackgroundTransparency = 0.15,
		BackgroundColor3 = Color3.fromRGB(12, 13, 15),
		Visible = false,
		ZIndex = z + 4,
		Parent = root,
	})
	Theme.make("UIPadding", {
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 6),
		Parent = tip,
	})

	local gun: GunModel.Gun? = nil
	local center = Vector3.zero
	local extent = Vector3.one
	local yaw, pitch, zoom = 0, 0.08, 1
	local selected: string? = nil
	local highlight: { [string]: boolean }? = nil
	local buttons: { [string]: { button: TextButton, data: Marker } } = {}
	local dragging = false
	local active = false
	local stepConn: RBXScriptConnection? = nil

	local function cameraCFrame(): CFrame
		local size = root.AbsoluteSize
		local aspect = if size.Y > 0 then size.X / size.Y else 16 / 9
		local vHalf = math.rad(FOV) / 2
		local hHalf = math.atan(math.tan(vHalf) * aspect)
		-- Fit the length across and the height up, from the side.
		local fit = math.max(extent.Z / 2 / math.tan(hHalf), extent.Y / 2 / math.tan(vHalf)) * 1.12
		local distance = fit * zoom + extent.X / 2
		-- yaw 0: from the gun's left (-X), muzzle (-Z) pointing left on screen.
		local offset = Vector3.new(
			-math.cos(pitch) * math.cos(yaw),
			math.sin(pitch),
			-math.cos(pitch) * math.sin(yaw)
		) * distance
		return CFrame.lookAt(center + offset, center)
	end

	local function paint(entry: { button: TextButton, data: Marker })
		local b = entry.button
		for _, child in b:GetChildren() do
			child:Destroy()
		end
		local isSelected = entry.data.path == selected
		local fits = highlight ~= nil and highlight[entry.data.path] == true
		local color = if isSelected
			then Theme.Colors.Accent
			elseif fits then Theme.Colors.Good
			else Color3.fromRGB(230, 230, 226)
		local zz = b.ZIndex + 1
		if entry.data.filled then
			ring(b, if isSelected then MARKER + 4 else MARKER, color, 0.25, zz)
			local dot = Theme.make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(if isSelected then 7 else 4, if isSelected then 7 else 4),
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				ZIndex = zz + 1,
				Parent = b,
			})
			Theme.corner(dot, 4)
		else
			local r = ring(b, if isSelected then MARKER + 2 else MARKER - 2, color, 1, zz)
			r.BackgroundTransparency = 0.7
			-- Crosshair ticks through the ring.
			for _, horizontal in { true, false } do
				Theme.make("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = if horizontal
						then UDim2.fromOffset(MARKER + 10, 1)
						else UDim2.fromOffset(1, MARKER + 10),
					BackgroundColor3 = color,
					BorderSizePixel = 0,
					ZIndex = zz + 1,
					Parent = b,
				})
			end
		end
	end

	local function step()
		if gun == nil then
			return
		end
		local cf = cameraCFrame()
		camera.CFrame = cf
		local size = root.AbsoluteSize
		local g = gun :: GunModel.Gun
		local hovered: string? = nil
		local mouse = UserInputService:GetMouseLocation()
		for path, entry in buttons do
			local world = g.slotPoints[path]
			if world == nil then
				entry.button.Visible = false
				continue
			end
			local p = cf:PointToObjectSpace(world)
			local x, y, visible = Gunsmith.project(p.X, p.Y, p.Z, FOV, size.X, size.Y)
			entry.button.Visible = visible
			entry.button.Position = UDim2.fromOffset(x, y)
			local abs = root.AbsolutePosition + Vector2.new(x, y)
			if visible and (mouse - abs).Magnitude <= MARKER / 2 + 2 then
				hovered = path
			end
		end
		local show = hovered or (if dragging then nil else selected)
		local entry = if show then buttons[show] else nil
		if entry ~= nil and entry.button.Visible then
			tip.Text = entry.data.label
			tip.Position = entry.button.Position + UDim2.fromOffset(MARKER / 2 + 6, -10)
			tip.Visible = true
		else
			tip.Visible = false
		end
	end

	local function setActive(on: boolean)
		active = on
		local c = stepConn
		if c ~= nil then
			c:Disconnect()
			stepConn = nil
		end
		if on then
			stepConn = RunService.RenderStepped:Connect(step)
		end
	end

	dragArea.MouseButton1Down:Connect(function()
		dragging = true
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if not active or not dragging or input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		yaw += input.Delta.X * TURN_RATE
		pitch = math.clamp(pitch + input.Delta.Y * TURN_RATE, -MAX_PITCH, MAX_PITCH)
	end)
	dragArea.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			zoom = math.clamp(zoom * (1 - input.Position.Z * 0.08), MIN_ZOOM, MAX_ZOOM)
		end
	end)

	local view = {} :: any
	view.root = root

	function view.show(_self: View, newGun: GunModel.Gun?, markers: { Marker }, reframe: boolean)
		local old = gun
		if old ~= nil then
			old.model:Destroy()
		end
		gun = newGun
		for _, entry in buttons do
			entry.button:Destroy()
		end
		table.clear(buttons)
		if newGun == nil then
			return
		end
		newGun.model.Parent = viewport
		if reframe then
			local cf, size = newGun.model:GetBoundingBox()
			center, extent = cf.Position, size
			yaw, pitch, zoom = 0, 0.08, 1
		end
		for i, m in markers do
			local b = Theme.make("TextButton", {
				Name = m.path,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(MARKER + 6, MARKER + 6),
				BackgroundTransparency = 1,
				Text = "",
				AutoButtonColor = false,
				ZIndex = z + 2 + (i % 2),
				Parent = root,
			}) :: TextButton
			local entry = { button = b, data = m }
			buttons[m.path] = entry
			paint(entry)
			b.Activated:Connect(function()
				onPick(m.path)
			end)
		end
		step()
	end

	function view.setSelected(_self: View, path: string?)
		selected = path
		for _, entry in buttons do
			paint(entry)
		end
	end

	function view.setHighlight(_self: View, paths: { [string]: boolean }?)
		highlight = paths
		for _, entry in buttons do
			paint(entry)
		end
	end

	function view.markerAt(_self: View, position: Vector2): string?
		for path, entry in buttons do
			local b = entry.button
			if b.Visible then
				local c = b.AbsolutePosition + b.AbsoluteSize / 2
				if (position - c).Magnitude <= MARKER / 2 + 3 then
					return path
				end
			end
		end
		return nil
	end

	function view.setActive(_self: View, on: boolean)
		setActive(on)
	end

	return view :: View
end

return GunsmithView
