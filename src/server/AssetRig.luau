--!strict
-- Prepares imported gun art at server start (see WeaponArt.luau): scales the
-- meshes, colours them, adds the Handle and the attachment points, and anchors
-- everything so GunModel can clone it. Runs once per server before players
-- join, so clients only ever see rigged models.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtAssets = require(ReplicatedStorage.Shared.ArtAssets)
local WeaponArt = require(ReplicatedStorage.Shared.WeaponArt)

local AssetRig = {}

local function textured(part: BasePart): boolean
	if part:IsA("MeshPart") and part.TextureID ~= "" then
		return true
	end
	return part:FindFirstChildOfClass("SurfaceAppearance") ~= nil
end

local function look(part: BasePart, l: WeaponArt.PartLook)
	-- Textured art (detail rework: markings, materials baked in) keeps its
	-- own look; the colour tint stays white so the texture shows as painted.
	if textured(part) then
		part.Color = Color3.new(1, 1, 1)
		return
	end
	part.Color = Color3.fromRGB(l.color[1], l.color[2], l.color[3])
	local ok, material = pcall(function(): Enum.Material
		return (Enum.Material :: any)[l.material]
	end)
	if ok and material ~= nil then
		part.Material = material
	end
end

-- rig.json "groups": factory pieces hidden when their slot changes. The FBX
-- import drops custom properties, so the Group attribute is set here unless
-- the model already carries one.
local function setGroup(part: BasePart, rig: WeaponArt.Rig)
	local groups = rig.groups
	local group = if groups then groups[part.Name] else nil
	if group ~= nil and part:GetAttribute("Group") == nil then
		part:SetAttribute("Group", group)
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
			look(d, WeaponArt.lookOf(d.Name))
			setGroup(d, rig)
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
	-- Every listed point the rig has (the rework's MagWell and Port, and every
	-- Mount_<slot>) becomes an attachment looking down the bore.
	for key, point in rig.points do
		local name = WeaponArt.attachmentName(key)
		if name ~= nil then
			attach(name, frame(point))
		end
	end
	-- The aim point sits on the rear sight and looks down the sight line.
	-- A gun without irons aims through its own built-in optic (BX-P57 ring).
	local rearSight = rig.points.RearAperture or rig.points.EyeRear
	local frontSight = rig.points.FrontPost or rig.points.EyeFront
	if rearSight ~= nil and frontSight ~= nil then
		attach("AimPoint", CFrame.lookAt(at(rearSight), at(frontSight)))
	end
	model.PrimaryPart = handle
end

-- Attachment art: scale to real size and add the attachments GunModel looks
-- for (Mount, AimPoint, Muzzle, LeftGrip, Light, Laser, Mount_<child slot>)
-- on an invisible "Base" part. The import maps Blender +X onto the model's -X
-- axis and +Z onto +Y, as with the guns.
local function rigMod(model: Model, rig: WeaponArt.Rig)
	-- Already rigged (by hand, or an earlier pass) when a Mount Attachment
	-- exists. A mesh part may itself be called "Mount" (a mount mod's body),
	-- so only an Attachment counts.
	for _, d in model:GetDescendants() do
		if d:IsA("Attachment") and d.Name == "Mount" then
			return
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
			look(d, WeaponArt.lookOf(d.Name))
			setGroup(d, rig)
		end
	end
	local _, size0 = model:GetBoundingBox()
	if size0.X > 0 then
		model:ScaleTo(model:GetScale() * WeaponArt.length(rig) / size0.X)
	end
	local box = model:GetBoundingBox()
	local forward = -box.RightVector
	local up = box.UpVector
	local right = forward:Cross(up)
	local function at(point: WeaponArt.Vec): Vector3
		local f, u, r = WeaponArt.offset(rig, point)
		return box.Position + forward * f + up * u + right * r
	end
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Size = Vector3.new(0.05, 0.05, 0.05)
	base.Transparency = 1
	base.Anchored = true
	base.CanCollide = false
	base.CanQuery = false
	base.CanTouch = false
	local mountPoint = rig.points.Mount or { 0, 0, 0 }
	local mountAt = at(mountPoint)
	base.CFrame = CFrame.lookAt(mountAt, mountAt + forward, up)
	base.Parent = model
	local function attach(name: string, world: CFrame)
		local a = Instance.new("Attachment")
		a.Name = name
		a.CFrame = base.CFrame:ToObjectSpace(world)
		a.Parent = base
	end
	attach("Mount", base.CFrame)
	-- Child slot seats (Mount_<child slot>) too, so parts on parts land here.
	for key, point in rig.points do
		local name = WeaponArt.modAttachmentName(key)
		if name ~= nil then
			local p = at(point)
			attach(name, CFrame.lookAt(p, p + forward, up))
		end
	end
	local eyeRear, eyeFront = rig.points.EyeRear, rig.points.EyeFront
	if eyeRear ~= nil and eyeFront ~= nil then
		attach("AimPoint", CFrame.lookAt(at(eyeRear), at(eyeFront), up))
	end
	model.PrimaryPart = base
end

-- Rigs every Model under Assets.<kind> that has a rig (see ArtAssets for the
-- layout: assets/<kind>/<id>.rbxm). A model without a rig entry stays
-- unrigged (GunModel then draws the stand-in), so say so.
local function rigAll(kind: string, getRig: (string) -> WeaponArt.Rig?, rigOne: (Model, WeaponArt.Rig) -> ())
	for _, model in ArtAssets.all(kind) do
		local rig = getRig(model.Name)
		if rig ~= nil then
			local ok, err = pcall(rigOne, model, rig)
			if not ok then
				warn(`[AssetRig] {kind} {model.Name}: {err}`)
			end
		else
			warn(`[AssetRig] {kind} {model.Name}: no rig entry in WeaponArt (tools/rig_to_weaponart.luau)`)
		end
	end
end

function AssetRig.start()
	rigAll("Weapons", WeaponArt.get, rigWeapon)
	rigAll("Mods", WeaponArt.getMod, rigMod)
	-- Spare magazines: rigged like parts (Base + Mount at the feed lips).
	rigAll("Mags", WeaponArt.getMag, rigMod)
end

return AssetRig
