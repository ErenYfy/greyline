--!strict
-- Draws the things that lie about: found at a loot point or dropped by someone.
-- Guns are as big as in the hands of others (Guns/Size), the light models with the parts they really have (Shared/View/Lying
-- says how a thing lies).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Pose = require(ReplicatedStorage.Shared.View.Lying)
local Size = require(ReplicatedStorage.Shared.Guns.Size)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Lying = {}

local TURN = 0.12 -- how far from straight a thing on a table lies
local DOWN = Vector3.new(0, -2.5, 0) -- how far to look for the floor

type Bit = { part: BasePart, at: CFrame, size: Vector3 }

local function bit(part: BasePart, at: CFrame, ofGun: boolean): Bit
	return if ofGun
		then { part = part, at = Size.at(at), size = part.Size * Size.SCALE }
		else { part = part, at = at, size = part.Size }
end
type Where = (size: Vector3) -> CFrame

-- The place it lies on, turned a little differently for each thing.
local function floor(at: CFrame): CFrame
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	local hit = workspace:Raycast(at.Position + Vector3.new(0, 0.5, 0), DOWN, params)
	local spot = if hit then hit.Position else at.Position - Vector3.new(0, 0.2, 0)
	local up = if hit then hit.Normal else Vector3.yAxis
	local turn = (spot.X * 12.9 + spot.Z * 78.2) % (2 * math.pi)
	local ahead = Vector3.new(math.sin(turn), 0, math.cos(turn))
	local right = ahead:Cross(up)
	if right.Magnitude < 0.1 then
		right = Vector3.xAxis
	end
	return CFrame.fromMatrix(spot, right.Unit, up)
end

-- A spot somebody chose: the thing lies along it, a little askew.
local function chosen(at: CFrame, size: Vector3): CFrame
	local spot = at * CFrame.new(0, -0.2, 0)
	local ask = math.sin(spot.X * 12.9 + spot.Z * 78.2)
	local along = if size.Z > size.X then math.pi / 2 else 0
	return spot * CFrame.Angles(0, along + (if ask > 0 then math.pi else 0) + math.sin(ask * 40) * TURN, 0)
end

-- Runs `use` with the pieces once they are here; not at all when there are none.
local function pieces(id: string, look: string?, use: (bits: { Bit }, stands: boolean) -> ())
	local def = Items.get(id)
	if def == nil then
		return -- a crate is a model of the map, a body is a person
	end
	if def.gun then
		local item = if look then Written.read(look) else nil
		Models.light(id, item, function()
			local bits: { Bit } = {}
			for _, piece in Pieces.of(Models.find, id, item, true) do
				table.insert(bits, bit(piece.part, piece.rest, true))
			end
			use(bits, false)
		end)
		return
	end
	local home, meshes = Pieces.builtIn(id)
	if home then
		Models.light(home, nil, function()
			local bits: { Bit } = {}
			for _, piece in Pieces.of(Models.find, home, nil, true) do
				if table.find(meshes, piece.name) then
					table.insert(bits, bit(piece.part, piece.rest, true))
				end
			end
			use(bits, false)
		end)
		return
	end
	local shelf = Models.shelf(id)
	local light = `{shelf}Lite/{id}`
	local name = if shelf == "GunParts" then light else `{shelf}/{id}`
	local function got(from: string)
		local source = Models.find(from, id)
		local bits: { Bit } = {}
		for _, part in if source then source:GetDescendants() else {} do
			if part:IsA("BasePart") then
				table.insert(bits, bit(part, part.CFrame, shelf == "GunParts"))
			end
		end
		if def.ammo and #bits == 1 then
			local one = bits[1]
			for i, at in Pose.few(one.part.Size) do
				bits[i] = { part = one.part, at = at * one.at, size = one.size }
			end
		end
		use(bits, shelf == "Items")
	end
	Models.with({ name }, function()
		if Models.missing(light) then
			Models.with({ `{shelf}/{id}` }, function()
				got(shelf)
			end)
		else
			got(string.split(name, "/")[1])
		end
	end)
end

local function assemble(id: string, bits: { Bit }, stands: boolean, where: Where): (Model, Vector3)
	local boxes: { Pose.Box } = {}
	for i, each in bits do
		boxes[i] = { at = each.at, size = each.size }
	end
	local rest, size = Pose.solve(boxes, stands)
	local on = where(size)
	local at = on * rest
	local model = Instance.new("Model")
	model.Name = id
	model.WorldPivot = on
	for _, each in bits do
		local part = each.part:Clone()
		part.Size = each.size
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
		part.CastShadow = false
		part.CFrame = at * each.at
		part.Parent = model
	end
	return model, size
end

-- Shows the item `id` where `spot` is, as a child of it: on the floor below, or
-- just there if it was `laid` so.
function Lying.put(spot: BasePart, id: string, look: string?, laid: boolean?)
	pieces(id, look, function(bits, stands)
		if spot.Parent and #bits > 0 then
			local model = assemble(id, bits, stands, function(size)
				return if laid then chosen(spot.CFrame, size) else floor(spot.CFrame)
			end)
			spot:ClearAllChildren() -- when it was asked for twice
			model.Parent = spot
		end
	end)
end

-- The item as it lies, for somewhere else than the map: its pivot is the middle
-- of its underside. `use` gets it once it is here, not at all without a model.
function Lying.model(id: string, look: string?, use: (model: Model, size: Vector3) -> ())
	pieces(id, look, function(bits, stands)
		if #bits > 0 then
			use(assemble(id, bits, stands, function()
				return CFrame.identity
			end))
		end
	end)
end

return Lying
