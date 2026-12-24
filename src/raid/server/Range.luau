--!strict
-- A plain shooting range to test guns on until the real map is built: steel
-- targets at known distances that fall when hit and stand up again.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

local Extracts = require(ReplicatedStorage.Shared.Raid.Extracts)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Loot = require(ServerScriptService.Common.Loot)
local Saves = require(ServerScriptService.Common.Saves)

local Range = {}

local METRE = 3.57
local DISTANCES = { 10, 25, 50, 100, 200, 300 } -- metres
local LANE_WIDTH = 70
local LENGTH = 1300

local folder = Instance.new("Folder")
folder.Name = "Range"

local function part(name: string, size: Vector3, at: CFrame, material: Enum.Material, colour: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = at
	p.Material = material
	p.Color = colour
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = folder
	return p
end

local function sign(text: string, at: CFrame)
	local board = part("Sign", Vector3.new(4, 1.6, 0.15), at, Enum.Material.Metal, Color3.fromRGB(52, 56, 50))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.fromRGB(230, 226, 210)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = gui
end

local function target(at: CFrame)
	local hinge = at * CFrame.new(0, 0.4, 0)
	local plate = part(
		"Target",
		Vector3.new(1.6, 4.4, 0.18),
		hinge * CFrame.new(0, 2.4, 0),
		Enum.Material.Metal,
		Color3.fromRGB(214, 210, 198)
	)
	plate.PivotOffset = CFrame.new(0, -2.4, 0)
	plate:AddTag("RangeTarget")
	part(
		"Post",
		Vector3.new(0.3, 0.5, 0.3),
		at * CFrame.new(0, 0.25, 0.3),
		Enum.Material.Metal,
		Color3.fromRGB(60, 58, 54)
	)
end

-- Call for each bullet hit. Knocks a plate over and stands it up again.
function Range.hit(result: RaycastResult)
	local plate = result.Instance
	if not plate:HasTag("RangeTarget") or plate:GetAttribute("Down") then
		return
	end
	plate:SetAttribute("Down", true)
	local up = plate:GetPivot()
	local function swing(to: CFrame, time: number)
		local goal = { CFrame = to * plate.PivotOffset:Inverse() }
		local tween = TweenService:Create(plate, TweenInfo.new(time, Enum.EasingStyle.Quad), goal)
		tween:Play()
		tween.Completed:Wait()
	end
	swing(up * CFrame.Angles(math.rad(-88), 0, 0), 0.22)
	task.wait(2)
	swing(up, 0.5)
	plate:SetAttribute("Down", nil)
end

function Range.build()
	local ground = Color3.fromRGB(104, 96, 74)
	part(
		"Ground",
		Vector3.new(700, 2, LENGTH + 400),
		CFrame.new(0, -1, -LENGTH / 2),
		Enum.Material.Grass,
		ground
	)
	part(
		"Pad",
		Vector3.new(90, 0.2, 26),
		CFrame.new(0, 0.1, 12),
		Enum.Material.Concrete,
		Color3.fromRGB(132, 130, 124)
	)
	part(
		"Berm",
		Vector3.new(320, 46, 40),
		CFrame.new(0, 10, -LENGTH),
		Enum.Material.Ground,
		Color3.fromRGB(98, 82, 60)
	)
	for x = -30, 30, 15 do
		part(
			"Bench",
			Vector3.new(6, 0.25, 2.4),
			CFrame.new(x, 2.9, 1),
			Enum.Material.WoodPlanks,
			Color3.fromRGB(120, 92, 62)
		)
		for _, side in { -2.6, 2.6 } do
			part(
				"BenchLeg",
				Vector3.new(0.3, 2.7, 2),
				CFrame.new(x + side, 1.45, 1),
				Enum.Material.WoodPlanks,
				Color3.fromRGB(100, 76, 52)
			)
		end
	end
	for _, metres in DISTANCES do
		local z = -metres * METRE
		sign(`{metres} m`, CFrame.new(LANE_WIDTH / 2 + 3, 2, z))
		for x = -LANE_WIDTH / 2 + 10, LANE_WIDTH / 2 - 10, 12.5 do
			target(CFrame.new(x, 0, z))
		end
	end
	-- A corner to check the gun against walls and around cover.
	part(
		"Wall",
		Vector3.new(1, 10, 16),
		CFrame.new(-44, 5, 8),
		Enum.Material.Brick,
		Color3.fromRGB(128, 92, 76)
	)
	part(
		"Wall",
		Vector3.new(14, 10, 1),
		CFrame.new(-50, 5, 0),
		Enum.Material.Brick,
		Color3.fromRGB(128, 92, 76)
	)

	local spawnPoint = part(
		"PlayerSpawn",
		Vector3.new(10, 0.2, 6),
		CFrame.new(0, 0.2, 16),
		Enum.Material.Concrete,
		Color3.new()
	)
	spawnPoint.Transparency = 1
	spawnPoint.CanCollide = false
	spawnPoint:AddTag("PlayerSpawn")

	-- All the ways out behind the pad, and what they ask for next to them.
	for i, def in Extracts.list do
		local x = (i - 3.5) * 26
		local pad = part(
			"Extract",
			Vector3.new(16, 12, 16),
			CFrame.new(x, 6, 70),
			Enum.Material.Concrete,
			Color3.new()
		)
		pad.Transparency = 1
		pad.CanCollide, pad.CanQuery, pad.CanTouch = false, false, false
		pad:SetAttribute("Id", def.id)
		pad:AddTag("Extract")
		sign(def.name, CFrame.new(x, 2, 62) * CFrame.Angles(0, math.pi, 0))
	end
	folder.Parent = workspace
	-- Once the rest of the server has started.
	task.defer(function()
		for i, id in { "key_freight_gate", "marks", "field_radio" } do
			local item = Inventory.new(id, Saves.newUid())
			if id == "marks" then
				item.count = 5000
			end
			Loot.drop(item, CFrame.new((i - 2) * 4, 3, 50))
		end
	end)
end

return Range
