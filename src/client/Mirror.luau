--!strict
-- A picture of yourself for the inventory, dressed as the server dressed you: a
-- copy of your character in a ViewportFrame. The lobby has no characters, so
-- there it copies ReplicatedStorage.Mannequins.<user id> when there is one.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Mirror = {
	frame: ViewportFrame,
	refresh: (self: Mirror) -> (),
}

local Mirror = {}
Mirror.__index = Mirror

local FOV = 24
local AGAIN = 0.4 -- the server needs a moment to put new gear on

local function subject(): Model?
	local player = Players.LocalPlayer
	local folder = ReplicatedStorage:FindFirstChild("Mannequins")
	local model = player.Character or (folder and folder:FindFirstChild(tostring(player.UserId)))
	return if model and model:IsA("Model") then model else nil
end

function Mirror.new(parent: Instance): Mirror
	local frame = Instance.new("ViewportFrame")
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(120, 112, 98)
	frame.LightColor = Color3.fromRGB(255, 226, 184)
	frame.LightDirection = Vector3.new(-0.6, -1, -0.8)
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Parent = parent
	return setmetatable({ frame = frame, camera = camera, waiting = false }, Mirror) :: any
end

local function show(self: any)
	local old = self.frame:FindFirstChildOfClass("Model")
	if old then
		old:Destroy()
	end
	local model = subject()
	if model == nil then
		return
	end
	model.Archivable = true
	local copy = model:Clone()
	copy:RemoveTag("Soldier") -- only a picture: nobody to dress or to see at night
	for _, thing in copy:GetDescendants() do
		if thing:IsA("LuaSourceContainer") or thing:IsA("Sound") then
			thing:Destroy()
		elseif thing:IsA("BasePart") then
			thing.Anchored = true
			thing.LocalTransparencyModifier = 0 -- first person hides your own body
		end
	end
	copy:PivotTo(CFrame.new())
	copy.Parent = self.frame
	-- From a little to the side, as far away as the whole body needs.
	local box, size = copy:GetBoundingBox()
	local away = size.Y * 0.6 / math.tan(math.rad(FOV / 2))
	local eye = box.Position
		+ CFrame.Angles(0, math.rad(-16), 0):VectorToWorldSpace(Vector3.new(0, 0.2, -away))
	self.camera.CFrame = CFrame.lookAt(eye, box.Position)
end

-- Shows you as you are now, and once more when the server has caught up.
function Mirror.refresh(self: any)
	show(self)
	if self.waiting then
		return
	end
	self.waiting = true
	task.delay(AGAIN, function()
		self.waiting = false
		if self.frame.Visible then
			show(self)
		end
	end)
end

return Mirror
