--!strict
-- A flat field with walls for the whole raid server: rays meet boxes and
-- bodies, characters walk where they're told. Everything else is the real game.
local arena = require("./arena")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local field = {}

export type Block = { low: any, high: any, thing: any }

local FLAT = Vector3.new(1, 0, 1)

function field.block(name: string, low: any, high: any): Block
	local thing = instances.new("Part", name)
	thing.CFrame, thing.Size = CFrame.new((low + high) / 2), high - low
	return { low = low, high = high, thing = thing }
end

-- Share of the way at which a line enters a box, or nil.
local function enter(from: any, move: any, low: any, high: any): number?
	local first, last = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local o, d, a, b = from[axis], move[axis], low[axis], high[axis]
		if math.abs(d) < 1e-9 then
			if o < a or o > b then
				return nil
			end
		else
			local t0, t1 = (a - o) / d, (b - o) / d
			first, last = math.max(first, math.min(t0, t1)), math.min(last, math.max(t0, t1))
			if first > last then
				return nil
			end
		end
	end
	return if first > 0 then first else nil
end

function field.marker(world: any, tag: string, at: any, attributes: { [string]: any })
	local part = instances.new("Part", tag, world.workspace)
	part.Position = at
	part.CFrame = CFrame.new(at)
	part:AddTag(tag)
	for name, value in attributes do
		part:SetAttribute(name, value)
	end
end

local function characters(world: any): { any }
	local list = {}
	for _, thing in world.workspace:GetChildren() do
		for _, model in if thing.ClassName == "Folder" then thing:GetChildren() else { thing } do
			if model.ClassName == "Model" and model:FindFirstChildOfClass("Humanoid") then
				table.insert(list, model)
			end
		end
	end
	return list
end

-- A flat field with walls. Characters walk at their WalkSpeed towards their goal.
function field.new(walls: { Block }, seed: number?, together: any?): any
	local world = Server.new(together)
	world.dice = arena.random(seed or 5)
	local blocks = table.clone(walls)
	table.insert(blocks, field.block("Ground", Vector3.new(-900, -5, -900), Vector3.new(900, 0, 900)))

	local function ignored(thing: any, params: any): boolean
		for _, skip in params and params.FilterDescendantsInstances or {} do
			if thing == skip or thing:IsDescendantOf(skip) then
				return true
			end
		end
		return false
	end
	world.wall = function(from: any, move: any, params: any)
		local best, thing, box = 1.001, nil, nil
		for _, b in blocks do
			local at = enter(from, move, b.low, b.high)
			if at and at < best then
				best, thing, box = at, b.thing, b
			end
		end
		-- Grenades and falling things go past people.
		for _, character in if params and params.CollisionGroup == "Debris" then {} else characters(world) do
			-- Boxes only matter when the line comes near the body.
			local middle = character.PrimaryPart.Position
			local along = math.clamp((middle - from):Dot(move) / math.max(move:Dot(move), 1e-6), 0, 1)
			if (from + move * along - middle).Magnitude < 6 and not ignored(character, params) then
				for _, part in character:GetChildren() do
					if part.ClassName == "Part" and part.Size and part.Name ~= "HeldGun" then
						local at =
							enter(from, move, part.Position - part.Size / 2, part.Position + part.Size / 2)
						if at and at < best then
							best, thing, box = at, part, nil
						end
					end
				end
			end
		end
		if thing == nil then
			return nil
		end
		local up = box ~= nil and box.thing.Name == "Ground"
		return {
			Instance = thing,
			Position = from + move * best,
			Normal = if up then Vector3.yAxis else Vector3.xAxis,
			Material = nil,
		}
	end
	world.room = function(at: any, size: any)
		local low, high = at.Position - size / 2, at.Position + size / 2
		for _, b in blocks do
			if
				low.X < b.high.X
				and high.X > b.low.X
				and low.Y < b.high.Y
				and high.Y > b.low.Y
				and low.Z < b.high.Z
				and high.Z > b.low.Z
			then
				return { b.thing }
			end
		end
		return {}
	end
	-- Paths come from the practice arena, which knows the way around boxes.
	local flat = {}
	for _, b in walls do
		table.insert(flat, { x0 = b.low.X, x1 = b.high.X, z0 = b.low.Z, z1 = b.high.Z, height = b.high.Y })
	end
	local map = arena.new(flat, 1, 700)
	world.path = function(from: any, to: any)
		return arena.path(map, from * FLAT, to * FLAT)
	end
	world.physics = function(dt: number)
		for _, character in characters(world) do
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = humanoid.Health > 0 and character:FindFirstChild("HumanoidRootPart")
			if not root then
				continue
			end
			local offset = if humanoid.goal then (humanoid.goal - root.Position) * FLAT else Vector3.zero
			local reach = humanoid.WalkSpeed * dt
			local move = if offset.Magnitude > reach then offset.Unit * reach else offset
			local turn = root:FindFirstChildOfClass("AlignOrientation")
			local facing = if turn and turn.Enabled then turn.CFrame else root.CFrame.Rotation
			instances.move(character, CFrame.new(root.Position + move) * facing)
			root.AssemblyLinearVelocity = move / dt
		end
	end
	return world
end

field.characters = characters

-- Everyone who joins has many raids behind them. Newcomers among themselves meet no boss
-- (Shared/Raid/Newcomer). Before `boot`.
function field.veterans(world: any)
	world.load("Saves").onLoaded(function(_, data)
		data.progress.record.raids = 50
	end)
end

return field
