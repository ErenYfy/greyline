--!strict
-- Prepares imported gun art at server start (see WeaponArt.luau): scales the
-- meshes, colours them, adds the Handle and the attachment points, and anchors
-- everything so GunModel can clone it. Runs once per server before players
-- join, so clients only ever see rigged models.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponArt = require(ReplicatedStorage.Shared.WeaponArt)

local AssetRig = {}

local function look(part: BasePart, l: WeaponArt.PartLook)
	part.Color = Color3.fromRGB(l.color[1], l.color[2], l.color[3])
	local ok, material = pcall(function(): Enum.Material
		return (Enum.Material :: any)[l.material]
	end)
	if ok and material ~= nil then
		part.Material = material
	end
end

local function rigWeapon(model: Model, rig: WeaponArt.Rig)
	if model:FindFirstChild("Handle") ~= nil then
		return -- already rigged by hand
	end
	local rear = model:FindFirstChild("Receiver", true)
	local front = model:FindFirstChild("Muzzle", true)
	if rear == nil or front == nil or not rear:IsA("BasePart") or not front:IsA("BasePart") then
		warn(`[AssetRig] {model.Name}: missing Receiver or Muzzle`)
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			look(d, WeaponArt.LOOKS[d.Name] or WeaponArt.DEFAULT_LOOK)
		end
	end

	-- Real size: the longest side of the import is the gun's length.
	local _, size0 = model:GetBoundingBox()
	local longest = math.max(size0.X, size0.Y, size0.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * WeaponArt.length(rig) / longest)
	end
	local box, size = model:GetBoundingBox()
	-- The bore runs along the box's longest side; Receiver -> Muzzle only says
	-- which way. (The receiver's own centre sits off the bore, so using it as
	-- the direction turned the sight line a few degrees.)
	local axis = if size.X >= size.Y and size.X >= size.Z
		then box.RightVector
		elseif size.Z >= size.Y then box.LookVector
		else box.UpVector
	if axis:Dot(front.Position - rear.Position) < 0 then
		axis = -axis
	end
	local forward = Vector3.new(axis.X, 0, axis.Z)
	if forward.Magnitude < 1e-3 then
		forward = Vector3.xAxis
	end
	forward = forward.Unit
	local up = Vector3.yAxis
	local right = forward:Cross(up)
	-- Sideways, measure from the barrel's centre line rather than the box
	-- centre: the box is lopsided (charging handle, ejection port) and the
	-- import may mirror it, which put the sights a hair off the screen centre.
	local centreLine = box.Position + right * (front.Position - box.Position):Dot(right)
	local function at(point: WeaponArt.Vec): Vector3
		local f, u = WeaponArt.offset(rig, point)
		local r = -point[2] * WeaponArt.STUDS_PER_METRE
		return centreLine + forward * f + up * u + right * r
	end
	local function frame(point: WeaponArt.Vec): CFrame
		local p = at(point)
		return CFrame.lookAt(p, p + forward)
	end

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.1, 0.1, 0.1)
	handle.Transparency = 1
	handle.Anchored = true
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	local trigger = rig.points.Trigger or rig.points.PistolGrip
	handle.CFrame = frame(trigger)
	handle.Parent = model

	local function attach(name: string, world: CFrame)
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = handle.CFrame:ToObjectSpace(world)
		a.Parent = handle
	end
	for key, name in WeaponArt.ATTACHMENTS do
		local point = rig.points[key]
		if point ~= nil then
			attach(name, frame(point))
		end
	end
	-- The aim point sits on the rear sight and looks down the sight line.
	local rearSight = rig.points.RearAperture
	local frontSight = rig.points.FrontPost
	if rearSight ~= nil and frontSight ~= nil then
		attach("AimPoint", CFrame.lookAt(at(rearSight), at(frontSight)))
	end
	model.PrimaryPart = handle
end

function AssetRig.start()
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local weapons = assets and assets:FindFirstChild("Weapons")
	if weapons == nil then
		return
	end
	for _, model in weapons:GetChildren() do
		local rig = WeaponArt.get(model.Name)
		if model:IsA("Model") and rig ~= nil then
			local ok, err = pcall(rigWeapon, model, rig)
			if not ok then
				warn(`[AssetRig] {model.Name}: {err}`)
			end
		end
	end
end

return AssetRig
