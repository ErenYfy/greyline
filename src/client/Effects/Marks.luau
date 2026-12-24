--!strict
-- Bullet holes, scorch marks and blood on surfaces. The oldest are used again.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local Speed = require("../Speed")

type Mark = { part: Part, picture: Decal, on: Instance?, weld: WeldConstraint, name: string, fade: Tween? }

local Marks = {}

local THICK = 0.02
local EVERY = 1 -- seconds between looks for marks whose wall is gone
local AWAY = CFrame.new(0, -4000, 0)

local marks: { Mark } = {}
local turn = 0
local folder: Instance

local function new(): Mark
	local part = Instance.new("Part")
	part.Name = "Mark"
	part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
	part.Massless = true
	part.Anchored = true
	part.Transparency = 1
	local picture = Instance.new("Decal")
	picture.Face = Enum.NormalId.Front
	picture.Parent = part
	local weld = Instance.new("WeldConstraint")
	weld.Enabled = false
	weld.Part0 = part
	weld.Parent = part
	part.Parent = folder
	return { part = part, picture = picture, on = nil, weld = weld, name = "" }
end

local function clear(mark: Mark)
	mark.on = nil
	if mark.fade then
		mark.fade:Cancel()
		mark.fade = nil
	end
	mark.weld.Enabled = false
	mark.part.Anchored = true
	mark.part.CFrame = AWAY
end

-- Things that move take their marks along.
local function moves(on: Instance): boolean
	if not on:IsA("BasePart") or on:IsA("Terrain") then
		return false
	end
	if not on.Anchored then
		return true
	end
	local model = on:FindFirstAncestorOfClass("Model")
	while model do
		if model:HasTag("Door") then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

-- Whether the surface goes on as far as the mark reaches.
local function fits(at: CFrame, size: number, params: RaycastParams): boolean
	for _, corner in
		{ Vector3.new(1, 1, 0), Vector3.new(-1, 1, 0), Vector3.new(1, -1, 0), Vector3.new(-1, -1, 0) }
	do
		local from = at * (corner * size * 0.36 - Vector3.zAxis * 0.2)
		if workspace:Raycast(from, -at.LookVector * 0.4, params) == nil then
			return false
		end
	end
	return true
end

-- Leaves a mark where a ray hit. With `stays` it fades away in that many seconds.
-- Big ones look first whether there's room, smaller ones don't need to.
function Marks.add(name: string, hit: RaycastResult, size: number, params: RaycastParams?, stays: number?)
	local id = Pictures.mark(name, math.random())
	if id == nil then
		return
	end
	local at = CFrame.lookAt(
		hit.Position,
		hit.Position + hit.Normal,
		if math.abs(hit.Normal.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	) * CFrame.Angles(0, 0, math.random() * 2 * math.pi)
	if params then
		while not fits(at, size, params) do
			size *= 0.6
			if size < 0.3 then
				return
			end
		end
	end
	turn = turn % Speed.now().marks + 1
	marks[turn] = marks[turn] or new()
	local mark = marks[turn]
	clear(mark)
	mark.on, mark.name = hit.Instance, name
	mark.picture.Texture = id
	mark.picture.Transparency = 0
	if stays then
		local info = TweenInfo.new(stays, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local fade = TweenService:Create(mark.picture, info, { Transparency = 1 })
		fade:Play()
		mark.fade = fade
	end
	local part = mark.part
	part.Size = Vector3.new(size, size, THICK)
	-- Two in the same place don't lie at the same height, or they would flicker.
	part.CFrame = at * CFrame.new(0, 0, THICK / 2 - 0.012 - 0.012 * (turn % 6) / 6)
	if moves(hit.Instance) then
		mark.weld.Part1 = hit.Instance :: BasePart
		mark.weld.Enabled = true
		part.Anchored = false
	end
end

function Marks.start(parent: Instance)
	folder = parent
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		if since < EVERY then
			return
		end
		since = 0
		for i = #marks, 1, -1 do
			local mark = marks[i]
			if i > Speed.now().marks or mark.part.Parent == nil then
				mark.part:Destroy()
				table.remove(marks, i)
			elseif mark.on and not mark.on:IsDescendantOf(workspace) then
				clear(mark)
			end
		end
	end)
end

return Marks
