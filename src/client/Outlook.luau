--!strict
-- What is seen while the raid waits for the others: a slow look around the place
-- they are going to, out of focus and dark behind the words (Raid/HudLayout).
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Outlook = {}

local UP = 11 -- studs above the ground where people start
local AROUND = math.rad(1.6) -- per second
local TIP = math.rad(-4)
local OPENS = 2.5 -- seconds
local LEAST = 45 -- studs of view, or there is only a wall to be seen
local TURNS = 16

local share = 0
local at: CFrame? = nil -- from where, once there is something to see
local looked = 0
local blur: BlurEffect? = nil

-- How much of it is there, 0 to 1.
function Outlook.share(): number
	return share
end

-- The start with the longest view, of a few of them.
local function choose(): CFrame?
	local starts = CollectionService:GetTagged("PlayerSpawn")
	local best: CFrame?, most = nil, LEAST
	for i = 1, math.min(#starts, 6) do
		local start = starts[math.random(#starts)]
		if not start:IsA("BasePart") then
			continue
		end
		local eye = start.Position + Vector3.new(0, UP, 0)
		if workspace:Raycast(eye, Vector3.new(0, -60, 0)) == nil then
			continue -- not here yet
		end
		for turn = 1, TURNS do
			local way = CFrame.Angles(0, turn / TURNS * 2 * math.pi, 0)
			local hit = workspace:Raycast(eye, way.LookVector * 200)
			local free = if hit then hit.Distance else 199
			if free > most then
				best, most = CFrame.new(eye) * way, free
			end
		end
	end
	return best
end

local function clear()
	if at == nil then
		return
	end
	at, share = nil, 0
	if blur then
		blur.Enabled = false
	end
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
	end
end

-- `waiting` says whether it is still time for this.
function Outlook.start(waiting: () -> boolean)
	local since = 0
	RunService:BindToRenderStep("Outlook", Enum.RenderPriority.Camera.Value + 6, function(dt)
		local camera = workspace.CurrentCamera
		if camera == nil or not waiting() then
			clear()
			return
		end
		if at == nil then
			local now = os.clock()
			if now - looked < 1 then
				return
			end
			looked, since = now, 0
			at = choose()
			if at == nil then
				return
			end
		end
		since += dt
		share = math.min(1, since / OPENS)
		if blur == nil then
			local new = Instance.new("BlurEffect")
			new.Name, new.Size = "Outlook", 12
			new.Parent = Lighting
			blur = new
		end
		(blur :: BlurEffect).Enabled = true
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = (at :: CFrame)
			* CFrame.Angles(0, math.sin(since * AROUND / 0.35) * 0.35, 0)
			* CFrame.Angles(TIP, 0, 0)
	end)
end

return Outlook
