--!strict
-- The round or the clip in the fingers while a gun is loaded one at a time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoundInHand = {}

-- Its model stands on its base; in the hand it points along the barrel.
local LYING = CFrame.Angles(-math.pi / 2, 0, 0)

local shown: string? = nil
local root: Model? = nil
local parts: { BasePart } = {}
local rest: { CFrame } = {}

local function clear()
	if root then
		root:Destroy()
	end
	root, shown = nil, nil
	table.clear(parts)
	table.clear(rest)
end

local function make(id: string)
	clear()
	shown = id
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local items, clips =
		assets and assets:FindFirstChild("Items"), assets and assets:FindFirstChild("GunParts")
	local round = items and items:FindFirstChild(id)
	local source = round or (clips and clips:FindFirstChild(id))
	if source == nil then
		warn(`[Guns] no model for {id} in ReplicatedStorage.Assets.Items or GunParts`)
		return
	end
	local model = Instance.new("Model")
	model.Name = id
	local copy = source:Clone()
	copy.Parent = model
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			table.insert(parts, part)
			table.insert(rest, if round then LYING * part.CFrame else part.CFrame)
		end
	end
	model.Parent = workspace.CurrentCamera
	root = model
end

-- Every frame: which item, and where its end is. Nil for an empty hand.
function RoundInHand.show(id: string?, at: CFrame?)
	if id == nil or at == nil then
		if shown then
			clear()
		end
		return
	end
	if id ~= shown then
		make(id)
	end
	for i, part in parts do
		part.CFrame = at * rest[i]
	end
end

return RoundInHand
