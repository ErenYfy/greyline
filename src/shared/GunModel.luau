--!strict
-- A gun made of its real Blender parts, ready to be posed. Models live in
-- ReplicatedStorage.Assets.Guns.<id>, laid out in the gun's own space, and in
-- Assets.GunParts.<id> for parts, around the point where they mount.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require("./Items")
local Pieces = require("./Gunsmith/Pieces")

export type GunModel = {
	root: Model,
	parts: { BasePart },
	rest: { CFrame },
	names: { string },
	magazinePivot: CFrame,
	pose: (self: GunModel, gun: CFrame, moved: { [string]: CFrame }, magazine: CFrame?) -> (),
	destroy: (self: GunModel) -> (),
}

local GunModel = {}
GunModel.__index = GunModel

local AWAY = CFrame.new(0, -5000, 0)

function GunModel.exists(id: string): boolean
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local guns = assets and assets:FindFirstChild("Guns")
	return guns ~= nil and guns:FindFirstChild(id) ~= nil
end

-- Returns nil if the model isn't in the game. There are no stand-ins on purpose:
-- a missing gun should be obvious, not a grey block.
function GunModel.new(id: string, magazinePivot: Vector3, item: Items.Item?): GunModel?
	if not GunModel.exists(id) then
		warn(`[Guns] no model for {id} in ReplicatedStorage.Assets.Guns`)
		return nil
	end
	local root = Instance.new("Model")
	root.Name = id
	local self: any = setmetatable({
		root = root,
		parts = {},
		rest = {},
		names = {},
		magazinePivot = CFrame.new(magazinePivot),
	}, GunModel)
	for _, piece in Pieces.of((ReplicatedStorage :: any).Assets, id, item) do
		local part = piece.part:Clone()
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Parent = root
		table.insert(self.parts, part)
		table.insert(self.rest, piece.rest)
		table.insert(self.names, piece.name)
	end
	return self
end

function GunModel.pose(self: any, gun: CFrame, moved: { [string]: CFrame }, magazine: CFrame?)
	local frames = table.create(#self.parts)
	for i, name in self.names do
		if name == "Magazine" then
			frames[i] = if magazine then magazine * self.magazinePivot:Inverse() * self.rest[i] else AWAY
		else
			local move = moved[name]
			frames[i] = if move then gun * move * self.rest[i] else gun * self.rest[i]
		end
	end
	workspace:BulkMoveTo(self.parts, frames :: any, Enum.BulkMoveMode.FireCFrameChanged)
end

function GunModel.destroy(self: any)
	self.root:Destroy()
end

return GunModel
