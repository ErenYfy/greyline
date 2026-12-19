--!strict
-- Studio-only debug bench for first-person holds (Config.Debug.ViewmodelBench,
-- F7 toggles): shows two copies of the
-- viewmodel (gun + arms) floating ahead of the camera, turned to show the
-- gun's left and right sides, with markers on the grip points (red =
-- firing-hand grip, blue = support-hand grip). Lets hand placement be checked
-- from the side without a free camera. Does nothing outside Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local ViewmodelBench = {}

local enabled = Config.Debug.ViewmodelBench == true
local listeners: { () -> () } = {}

if RunService:IsStudio() then
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode ~= Enum.KeyCode.F7 then
			return
		end
		enabled = not enabled
		for _, f in listeners do
			f()
		end
	end)
end

-- Where each copy floats (camera space) and how it is turned.
local VIEWS: { CFrame } = {
	-- Left side: muzzle points left.
	CFrame.new(-1.7, 1.9, -5.5) * CFrame.Angles(0, math.rad(90), 0),
	-- Right side: muzzle points right.
	CFrame.new(1.7, 1.9, -5.5) * CFrame.Angles(0, math.rad(-90), 0),
}

local function marker(color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(0.14, 0.14, 0.14)
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

export type Bench = {
	-- `frames` lines up with the parts given to attach; `pivot` is the
	-- camera-space point the copies turn about; `grips` are world CFrames.
	update: (camera: CFrame, pivot: Vector3, frames: { CFrame }, grips: { CFrame }) -> (),
	destroy: () -> (),
}

function ViewmodelBench.attach(parts: { BasePart }): Bench?
	if not RunService:IsStudio() then
		return nil
	end
	local model: Model? = nil
	local copies: { { BasePart } } = {}
	local markers: { { Part } } = {}

	local function build()
		local m = Instance.new("Model")
		m.Name = "ViewmodelBench"
		for v = 1, #VIEWS do
			local list: { BasePart } = {}
			for _, p in parts do
				local c = p:Clone()
				for _, child in c:GetChildren() do
					if not (child:IsA("Texture") or child:IsA("Decal") or child:IsA("SurfaceAppearance")) then
						child:Destroy()
					end
				end
				c.Anchored = true
				c.CanCollide = false
				c.CanQuery = false
				c.CanTouch = false
				c.LocalTransparencyModifier = 0
				c.Parent = m
				table.insert(list, c)
			end
			copies[v] = list
			markers[v] = {
				marker(Color3.fromRGB(255, 40, 40), m),
				marker(Color3.fromRGB(40, 120, 255), m),
			}
		end
		m.Parent = Workspace
		model = m
	end

	local function clear()
		if model ~= nil then
			model:Destroy()
			model = nil
		end
		copies = {}
		markers = {}
	end

	local function refresh()
		if enabled and model == nil then
			build()
		elseif not enabled then
			clear()
		end
	end
	table.insert(listeners, refresh)
	refresh()

	local function update(camera: CFrame, pivot: Vector3, frames: { CFrame }, grips: { CFrame })
		if model == nil then
			return
		end
		local toCamera = camera:Inverse()
		for v, view in VIEWS do
			local place = camera * view * CFrame.new(-pivot) * toCamera
			local list = copies[v]
			local out: { CFrame } = {}
			for i = 1, #list do
				out[i] = place * (frames[i] or CFrame.identity)
			end
			local m = markers[v]
			for i, mk in m do
				table.insert(list, mk)
				table.insert(out, place * (grips[i] or CFrame.identity))
			end
			Workspace:BulkMoveTo(list, out, Enum.BulkMoveMode.FireCFrameChanged)
			for _ = 1, #m do
				table.remove(list)
			end
		end
	end

	local function destroy()
		clear()
		local i = table.find(listeners, refresh)
		if i ~= nil then
			table.remove(listeners, i)
		end
	end

	return { update = update, destroy = destroy }
end

return ViewmodelBench
