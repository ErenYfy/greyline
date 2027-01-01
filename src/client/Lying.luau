--!strict
-- Draws the things that lie about: found at a loot point or dropped by someone.
-- Guns are as big as in the hands of others (Guns/Size), the light models with the parts they really have (Shared/View/Lying
-- says how a thing lies).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Fit = require(ReplicatedStorage.Shared.Wear.Fit)
local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Pose = require(ReplicatedStorage.Shared.View.Lying)
local Sfx = require("./Sfx")
local Shapes = require(ReplicatedStorage.Shared.Wear.Shapes)
local Size = require(ReplicatedStorage.Shared.Guns.Size)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Lying = {}

local TURN = 0.12 -- how far from straight a thing on a table lies
local DOWN = Vector3.new(0, -2.5, 0) -- how far to look for the floor
local OVER = Vector3.new(0, 1, 0) -- and from how far above it, beside the middle
local LATE = 1 -- seconds after which nobody would believe that it still falls
local CARRIES = 45 -- studs its landing is heard

type Where = (size: Vector3) -> CFrame
type Bit = { part: BasePart, at: CFrame, size: Vector3, clear: number? }

export type How = {
	laid: boolean?, -- just there, see server/Loot
	turned: boolean?, -- on the floor, turned as its spot is
	from: CFrame?, -- it was dropped just now, by somebody here
}

local function bit(part: BasePart, at: CFrame, ofGun: boolean): Bit
	return if ofGun
		then { part = part, at = Size.at(at), size = part.Size * Size.SCALE }
		else { part = part, at = at, size = part.Size }
end

-- The place it lies on: turned as its spot is, or a little differently for each thing. On stairs
-- and slopes it leans on what is under it.
local function floor(at: CFrame, size: Vector3, turned: boolean?): CFrame
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	local hit = workspace:Raycast(at.Position + Vector3.new(0, 0.5, 0), DOWN, params)
	local spot = if hit then hit.Position else at.Position - Vector3.new(0, 0.2, 0)
	local turn: CFrame
	if turned then
		-- Its longer side along the spot's X.
		turn = at.Rotation * CFrame.Angles(0, if size.Z > size.X then math.pi / 2 else 0, 0)
	else
		turn = CFrame.Angles(0, (spot.X * 12.9 + spot.Z * 78.2) % (2 * math.pi), 0)
	end
	if hit == nil then
		return turn + spot
	end
	return Pose.rest(turn + spot, size, hit.Normal, function(point)
		local under = workspace:Raycast(point + OVER, DOWN, params)
		if under == nil then
			return nil, nil
		end
		local piece = under.Instance :: BasePart
		local on = piece.CFrame:PointToObjectSpace(under.Position) / piece.Size
		local treads, rises = piece:GetAttribute("Treads"), piece:GetAttribute("Rises")
		if type(treads) == "string" then
			return under.Position.Y, Pose.tread(treads, on.X + 0.5)
		end
		return under.Position.Y + (if type(rises) == "string"
			then Pose.rise(rises, on.X + 0.5, on.Z + 0.5)
			else 0),
			nil
	end)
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
	local with = if look then Worn.list(Written.read(look)) else {}
	if #with > 0 then
		-- A helmet with a visor or night vision on it: put together as on a head.
		table.insert(with, id)
		local names = {}
		for i, each in with do
			names[i] = `Wear/{each}`
		end
		Models.with(names, function()
			local bits: { Bit } = {}
			for _, piece in Fit.solve(with) do
				local source = Models.find("Wear", piece.item)
				local part = source and source:FindFirstChild(piece.name, true)
				if part and part:IsA("BasePart") and piece.body == "Head" then
					local lens = (Shapes.get(piece.item) :: any).lens
					table.insert(bits, {
						part = part,
						at = piece.offset * part.CFrame.Rotation,
						size = piece.size,
						clear = if lens and lens.name == piece.name then 1 - lens.alpha else nil,
					})
				end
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
			for i, at in Pose.few(one.size) do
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
		part.Transparency = each.clear or part.Transparency
		part.CFrame = at * each.at
		part.Parent = model
	end
	return model, size
end

-- Lets it fall out of a hand to where it lies.
local function fall(model: Model, id: string, hand: CFrame)
	local on = model.WorldPivot
	local held = on.Rotation * Pose.HELD + hand.Position
	local lasts = Pose.lasts(held.Position.Y - on.Position.Y)
	local since, touched = 0, false
	model:PivotTo(held)
	local running: RBXScriptConnection
	running = RunService.RenderStepped:Connect(function(dt)
		since += dt
		if model.Parent == nil then
			running:Disconnect() -- somebody was quick
			return
		end
		model:PivotTo(Pose.fall(held, on, since / lasts))
		if not touched and since / lasts >= Pose.LANDS then
			touched = true
			Sfx.at(Sounds.takes("loot/drop"), on.Position, 0.5, CARRIES)
			Sfx.at(Sounds.takes(WorldSounds.item(id)), on.Position, 0.35, CARRIES)
		end
		if since >= lasts then
			running:Disconnect()
		end
	end)
end

-- Shows the item `id` where `spot` is, as a child of it: on the floor below, or `how` it says.
function Lying.put(spot: BasePart, id: string, look: string?, how: How)
	local asked = os.clock()
	pieces(id, look, function(bits, stands)
		if spot.Parent and #bits > 0 then
			local model = assemble(id, bits, stands, function(size)
				return if how.laid then chosen(spot.CFrame, size) else floor(spot.CFrame, size, how.turned)
			end)
			spot:ClearAllChildren() -- when it was asked for twice
			model.Parent = spot
			if how.from and os.clock() - asked < LATE then
				fall(model, id, how.from)
			end
		end
	end)
end

-- The item as it lies, for somewhere else than the map: its pivot is the middle
-- of its underside. `use` gets it once it is here, not at all without a model.
-- `upright`: put down standing, as a backpack against a wall.
function Lying.model(id: string, look: string?, use: (model: Model, size: Vector3) -> (), upright: boolean?)
	pieces(id, look, function(bits, stands)
		if #bits > 0 then
			use(assemble(id, bits, stands or upright == true, function()
				return CFrame.identity
			end))
		end
	end)
end

return Lying
