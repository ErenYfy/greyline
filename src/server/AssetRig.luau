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
	local rear = model:FindFirstChild(rig.rearPart, true)
	local front = model:FindFirstChild(rig.frontPart, true)
	if rear == nil or front == nil or not rear:IsA("BasePart") or not front:IsA("BasePart") then
		warn(`[AssetRig] {model.Name}: missing {rig.rearPart} or {rig.frontPart}`)
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			look(d, rig.looks[d.Name] or rig.defaultLook)
		end
	end

	local _, size0 = model:GetBoundingBox()
	local longest = math.max(size0.X, size0.Y, size0.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * rig.length / longest)
	end
	local box, size = model:GetBoundingBox()
	local length = math.max(size.X, size.Y, size.Z)
	local flat = front.Position - rear.Position
	local forward = Vector3.new(flat.X, 0, flat.Z)
	if forward.Magnitude < 1e-3 then
		forward = Vector3.xAxis
	end
	forward = forward.Unit
	local up = Vector3.yAxis
	local right = forward:Cross(up)
	local scale = length / rig.length
	local function at(point: WeaponArt.Point): CFrame
		local f, u, r = WeaponArt.offset(rig, point)
		local p = box.Position + forward * (f * scale) + up * (u * scale) + right * (r * scale)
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
	handle.CFrame = at(rig.points.Handle or { x = 0, y = 0 })
	handle.Parent = model
	for name, point in rig.points do
		if name ~= "Handle" then
			local world = at(point)
			local front = rig.sightFront
			if name == "AimPoint" and front ~= nil then
				world = CFrame.lookAt(world.Position, at(front).Position)
			end
			local a = Instance.new("Attachment")
			a.Name = name
			a.CFrame = handle.CFrame:ToObjectSpace(world)
			a.Parent = handle
		end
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
