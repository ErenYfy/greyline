--!strict
-- The rail the Foreman calls his shift with (tag `Iron`, Ai/Rollcall): hangs it
-- up, and lets it ring and swing when he strikes it.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local HandSounds = require(ReplicatedStorage.Shared.HandSounds)
local Iron = require(ReplicatedStorage.Shared.Map.Iron)
local Net = require(ReplicatedStorage.Shared.Net)
local Sfx = require("./Sfx")

local Irons = {}

local LOUD, REACH, PITCH = 1.6, 520, 0.6 -- it carries over half the town
local STILL = 6 -- seconds after a blow it hangs still again
local SAME = 8 -- studs from where the blow is said to be

type Hung = {
	part: BasePart,
	folder: Model,
	pieces: { { part: BasePart, at: CFrame } },
	up: number,
	struck: number?,
	seen: number, -- how far it hung out of line last time
}

local irons: { [Instance]: Hung } = {}

local function place(iron: Hung, angle: number)
	-- Turns round where the chains are hooked in.
	local top = iron.part.CFrame * CFrame.new(0, iron.up, 0) * CFrame.Angles(angle, 0, 0)
	for _, piece in iron.pieces do
		piece.part.CFrame = top * CFrame.new(0, -iron.up, 0) * piece.at
	end
	iron.seen = angle
end

local function add(part: Instance)
	if not part:IsA("BasePart") or irons[part] then
		return
	end
	local long = part:GetAttribute("Up")
	local up = if type(long) == "number" then long else 1.5
	local folder = Instance.new("Model")
	folder.Name = "HangingRail"
	local iron: Hung = { part = part, folder = folder, pieces = {}, up = up, struck = nil, seen = 0 }
	for _, piece in Iron.pieces(up) do
		local new = Instance.new("Part")
		new.Size, new.Color = piece.size, piece.colour
		new.Material = (Enum.Material :: any)[piece.metal]
		new.Anchored = true
		new.CanCollide, new.CanTouch, new.CanQuery = false, false, false
		new.Parent = folder
		table.insert(iron.pieces, { part = new, at = CFrame.new(piece.at) })
	end
	place(iron, 0)
	folder.Parent = workspace
	irons[part] = iron
end

local function remove(part: Instance)
	local iron = irons[part]
	if iron then
		irons[part] = nil
		iron.folder:Destroy()
	end
end

function Irons.start()
	CollectionService:GetInstanceAddedSignal("Iron"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Iron"):Connect(remove)
	for _, part in CollectionService:GetTagged("Iron") do
		add(part)
	end
	Net.event("IronStruck").OnClientEvent:Connect(function(at: Vector3)
		-- Heard also where the thing itself is too far away to be here.
		Sfx.at(HandSounds.iron, at, LOUD, REACH, false, nil, PITCH)
		for _, iron in irons do
			if (iron.part.Position - at).Magnitude < SAME then
				iron.struck = os.clock()
			end
		end
	end)
	RunService.PreRender:Connect(function()
		local now = os.clock()
		for _, iron in irons do
			local since = if iron.struck then now - iron.struck else STILL
			if since < STILL then
				place(iron, Iron.swing(since))
			elseif iron.seen ~= 0 then
				place(iron, 0)
			end
		end
	end)
end

return Irons
