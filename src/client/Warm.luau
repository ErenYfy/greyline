--!strict
-- Keeps item pictures ready for pages that aren't open yet. Roblox only loads a
-- picture once it is drawn, and lets go of what isn't: so each is drawn here all
-- the time, two pixels big in a corner and too clear to be seen.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GunPicture = require("./GunPicture")
local Own = require("./Own")
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)

local Warm = {}

Warm.CLEAR = 0.99 -- what is all the way clear isn't drawn, and so not kept
local SIZE = 2 -- pixels
local GUN = Vector2.new(24, 8)
local SOLDIER = 32

local gui: ScreenGui? = nil
local guns: { [string]: GunPicture.Shot } = {}
local kept: { [string]: ImageLabel } = {}
local standing: ViewportFrame? = nil -- your soldier, while another place is shown
local SWATCHES, SWATCH = 64, 128 -- surfaces of a place at most; pixels all of them get
local ROW = 8 -- of them side by side
local swatches: ViewportFrame? = nil

-- All of it is for the pages of the lobby. Where the lobby and the raid are one place
-- (the test copies, they set InRaid) it rests out there: nothing in it is drawn, so
-- Roblox can let go of it. With a full stash that is about 120 MB (tools/speed/evening).
local function screen(): ScreenGui
	if gui then
		return gui
	end
	local made = Own.screen("Warm", -20)
	local player = Players.LocalPlayer
	local function follow()
		made.Enabled = player:GetAttribute("InRaid") ~= true
	end
	player:GetAttributeChangedSignal("InRaid"):Connect(follow)
	follow()
	gui = made
	return made
end

function Warm.keep(ids: { string })
	local to = screen()
	for _, id in ids do
		local picture = Pictures[id]
		if picture and kept[id] == nil then
			local label = Instance.new("ImageLabel")
			label.BackgroundTransparency = 1
			label.ImageTransparency = Warm.CLEAR
			label.Size = UDim2.fromOffset(SIZE, SIZE)
			label.Image = picture
			label.Parent = to
			kept[id] = label
		end
	end
end

-- The same for guns whose picture is made from their parts.
function Warm.guns(texts: { string })
	local to = screen()
	for _, text in texts do
		if guns[text] == nil then
			local shot = GunPicture.take(text, GUN.X, GUN.Y)
			guns[text] = shot
			local function show()
				GunPicture.fit(shot, GUN.X, GUN.Y)
			end
			shot.told = show
			shot.frame.ImageTransparency = Warm.CLEAR
			shot.frame.Parent = to
			if shot.ready then
				show()
			end
		end
	end
end

-- Their own guns change all the time: these are kept and those before let go.
local own: { string } = {}
function Warm.mine(texts: { string })
	local wanted: { [string]: boolean }, new: { string } = {}, {}
	for _, text in texts do
		if guns[text] == nil and not wanted[text] then
			table.insert(new, text)
		end
		wanted[text] = true
	end
	for i = #own, 1, -1 do
		if not wanted[own[i]] then
			GunPicture.give(guns[own[i]])
			guns[own[i]] = nil
			table.remove(own, i)
		end
	end
	Warm.guns(new)
	table.move(new, 1, #new, #own + 1, own)
end

-- The clothes of somebody who will be seen again in a moment: a copy of them is drawn
-- until then. Nil ends it.
function Warm.soldier(model: Model?)
	if standing then
		standing:Destroy()
		standing = nil
	end
	local root = model and model:FindFirstChildWhichIsA("BasePart")
	if model == nil or root == nil then
		return
	end
	local to = screen()
	local frame = Instance.new("ViewportFrame")
	frame.BackgroundTransparency = 1
	frame.ImageTransparency = Warm.CLEAR
	frame.Size = UDim2.fromOffset(SOLDIER, SOLDIER)
	local camera = Instance.new("Camera")
	camera.CFrame = CFrame.lookAt(root.Position + Vector3.new(0, 1, 9), root.Position)
	camera.Parent = frame
	frame.CurrentCamera = camera
	local copy = model:Clone()
	for _, part in copy:GetChildren() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = 0
		end
	end
	copy.Parent = frame
	frame.Parent = to
	standing = frame
end

-- What tells the look of a part from that of others, or nil when it has no picture.
local function surface(part: BasePart): string?
	if part:IsA("MeshPart") then
		local look = part:FindFirstChildOfClass("SurfaceAppearance")
		if look then
			-- A running game may not read which pictures it has (Studio, copy 36).
			return tostring(part:GetAttribute("Look") or `{part.MeshId} {part.Name} {look.Name}`)
		end
		return if part.TextureID ~= "" then part.TextureID else nil
	end
	return if part.MaterialVariant ~= "" then part.MaterialVariant else nil
end

-- The surfaces of a place nobody has come to yet: one small piece of each is drawn,
-- the biggest first. Walls were plain grey for three seconds without.
function Warm.surfaces(root: Instance)
	local largest: { [string]: BasePart }, names = {}, {} :: { string }
	local function area(part: BasePart): number
		local size = part.Size
		return size.X * size.Y * size.Z / math.max(0.01, math.min(size.X, size.Y, size.Z))
	end
	for _, part in root:GetDescendants() do
		local name = if part:IsA("BasePart") then surface(part) else nil
		if name then
			if largest[name] == nil then
				table.insert(names, name)
			end
			if largest[name] == nil or area(part :: BasePart) > area(largest[name]) then
				largest[name] = part :: BasePart
			end
		end
	end
	table.sort(names, function(a, b)
		return area(largest[a]) > area(largest[b])
	end)
	local to = screen()
	if swatches then
		swatches:Destroy()
	end
	local frame = Instance.new("ViewportFrame")
	frame.BackgroundTransparency = 1
	frame.ImageTransparency = Warm.CLEAR
	frame.Size = UDim2.fromOffset(SWATCH, SWATCH)
	for i = 1, math.min(#names, SWATCHES) do
		local part = largest[names[i]]:Clone()
		for _, thing in part:GetChildren() do
			if not thing:IsA("SurfaceAppearance") then
				thing:Destroy()
			end
		end
		part.Anchored = true
		part.LocalTransparencyModifier = 0
		part.Size *= 1 / math.max(part.Size.X, part.Size.Y, part.Size.Z)
		part.CFrame = CFrame.new((i - 1) % ROW - (ROW - 1) / 2, (ROW - 1) / 2 - (i - 1) // ROW, 0)
			* CFrame.Angles(0.6, 0.6, 0)
		part.Parent = frame
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.new(0, 0, ROW / 2 / math.tan(math.rad(15)) + 1)
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Parent = to
	swatches = frame
end

-- Whether all of these can be shown at once. What nobody keeps counts as there.
function Warm.ready(ids: { string }): boolean
	for _, id in ids do
		local label = kept[id]
		if label and label.IsLoaded == false then
			return false
		end
	end
	return true
end

function Warm.drop(ids: { string })
	for _, id in ids do
		if kept[id] then
			kept[id]:Destroy()
			kept[id] = nil
		end
	end
end

return Warm
