--!strict
-- Leaves out what nobody can see: the map's lamps that are far away, shadows of
-- all but the nearest ones, and the tiny pieces of distant soldiers.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rules = require(ReplicatedStorage.Shared.Speed)
local Speed = require("./Speed")

local Nearby = {}

local EVERY = 0.3 -- seconds
local HOLDERS = { "Gear", "HeldGun" }

local lit: { [BasePart]: boolean } = {}

local function lamps(eye: Vector3, level: Rules.Level)
	local near: { { part: BasePart, away: number } } = {}
	local dark = workspace:GetAttribute("Dark") == true
	for _, part in CollectionService:GetTagged("MapLamp") do
		if part:IsA("BasePart") and (dark or not part:GetAttribute("Night")) then
			local away = (part.Position - eye).Magnitude
			if away < level.lamps then
				table.insert(near, { part = part, away = away })
			end
		end
	end
	table.sort(near, function(a: { part: BasePart, away: number }, b: { part: BasePart, away: number })
		return a.away < b.away
	end)
	local on: { [BasePart]: boolean } = {}
	for i, lamp in near do
		local light = lamp.part:FindFirstChildWhichIsA("Light")
		if light then
			light.Shadows = i <= level.shadows
			light.Enabled = true
			on[lamp.part] = true
		end
	end
	for part in lit do
		local light = if on[part] then nil else part:FindFirstChildWhichIsA("Light")
		if light then
			light.Enabled = false
		end
	end
	lit = on
end

local function soldier(character: Model, eye: Vector3, view: number, level: Rules.Level)
	local away = (character:GetPivot().Position - eye).Magnitude
	for _, name in HOLDERS do
		local holder = character:FindFirstChild(name)
		for _, part in if holder then holder:GetChildren() else {} do
			-- The magazine is hidden by whoever changes it (Client/Acts).
			if not part:IsA("MeshPart") or part.Name == "Magazine" then
				continue
			end
			local size = math.max(part.Size.X, part.Size.Y, part.Size.Z)
			local hide = if Rules.seen(size, away, view, level.pixels) then 0 else 1
			if part.LocalTransparencyModifier ~= hide then
				part.LocalTransparencyModifier = hide
			end
			local shadow = away < level.gearShadows and size > 0.5 and part.Transparency < 0.2
			if part.CastShadow ~= shadow then
				part.CastShadow = shadow
			end
		end
	end
end

function Nearby.start()
	local waited = EVERY
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		local camera = workspace.CurrentCamera
		if waited < EVERY or camera == nil then
			return
		end
		waited = 0
		local eye, level = camera.CFrame.Position, Speed.now()
		lamps(eye, level)
		local own = Players.LocalPlayer.Character
		for _, character in CollectionService:GetTagged("Soldier") do
			if character ~= own and character:IsA("Model") then
				soldier(character, eye, camera.FieldOfView, level)
			end
		end
	end)
end

return Nearby
