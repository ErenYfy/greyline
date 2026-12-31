--!strict
-- What stands behind the mining town: the mist as a wall far out, because the
-- sky itself takes no mist, and the picture of the sky for the time of day.
-- Workspace's attribute SkyPictures says where those pictures are; without it
-- the sky stays as it is.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local TownSky = {}

local SIDES = 24
local FAR = 600 -- studs
local FACES = { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" }

local function picture()
	local where, name = workspace:GetAttribute("SkyPictures"), workspace:GetAttribute("SkyPicture")
	local sky: any = Lighting:FindFirstChildOfClass("Sky")
	if sky == nil or type(where) ~= "string" or type(name) ~= "string" then
		return
	end
	for _, face in FACES do
		sky[`Skybox{face}`] = `{where}{name}_{string.lower(face)}.jpg`
	end
end

function TownSky.start()
	if workspace:GetAttribute("Mist") ~= true then
		return
	end
	local bowl = Instance.new("Folder")
	bowl.Name = "Bowl"
	local walls: { [Part]: CFrame } = {}
	for i = 0, SIDES do
		local part = Instance.new("Part")
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
		part.CastShadow, part.Material, part.Color = false, Enum.Material.SmoothPlastic, Lighting.FogColor
		if i == 0 then
			part.Size = Vector3.new(FAR * 2.2, 2, FAR * 2.2)
			walls[part] = CFrame.new(0, -240, 0)
		else
			part.Size = Vector3.new(170, 900, 2)
			walls[part] = CFrame.Angles(0, math.rad(i * 360 / SIDES), 0) * CFrame.new(0, -420, -FAR)
		end
		part.Parent = bowl
	end
	bowl.Parent = workspace
	Lighting:GetPropertyChangedSignal("FogColor"):Connect(function()
		for part in walls do
			part.Color = Lighting.FogColor
		end
	end)
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if camera then
			local at = camera.CFrame.Position
			for part, frame in walls do
				part.CFrame = CFrame.new(at.X, 0, at.Z) * frame
			end
		end
	end)
	workspace:GetAttributeChangedSignal("SkyPicture"):Connect(picture)
	picture()
end

return TownSky
