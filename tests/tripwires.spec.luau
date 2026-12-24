--!strict
-- Grenades on wires: where one can hang, who sets it off, and that none is
-- lost or doubled when it goes up or comes down.
local harness = require("./harness")
local Server = require("./server")
local instances = require("./instances")
local Inventory = harness.shared("Inventory")
local Rules = harness.shared("Grenades/Tripwire")
local Vector3 = harness.Vector3

local HERE = Vector3.new(0, 3, 0)

-- A corridor along Z, 8 studs wide.
local function corridor(from: any, move: any): any
	if move.Y < -0.01 and math.abs(move.X) < 0.01 then
		return if from.Y > 0 and from.Y + move.Y <= 0 then Vector3.new(from.X, 0, from.Z) else nil
	elseif move.X > 0 and from.X < 4 and from.X + move.X >= 4 then
		return Vector3.new(4, from.Y, from.Z)
	elseif move.X < 0 and from.X > -4 and from.X + move.X <= -4 then
		return Vector3.new(-4, from.Y, from.Z)
	end
	return nil
end

local function start(): (any, any, any, any)
	local world = Server.new()
	world.wall = function(from: any, move: any)
		local at = corridor(from, move)
		return if at then { Position = at, Normal = Vector3.new(0, 1, 0) } else nil
	end
	world.boot({ Range = { build = function() end, hit = function() end } })
	local player, other = world.join(1, HERE), world.join(2, Vector3.new(0, 3, 40))
	world.pass(0.5)
	local inventory = world.load("InventoryServer")
	local person = inventory.person(player)
	table.clear(person.grids[1])
	local grenade = Inventory.new("grenade_frag", "wired")
	table.insert(person.grids[1], { x = 0, y = 0, turned = false, item = grenade })
	return world, player, other, inventory
end

local function move(world: any, player: any, at: any)
	player.Character.PivotTo = instances.move
	player.Character:PivotTo(harness.CFrame.new(at))
	world.load("Characters").moved(player, at)
	world.pass(0.1)
end

return {
	["it hangs across the way, between two solid things"] = function()
		local line = Rules.span(HERE, Vector3.new(0, -0.3, -1), corridor)
		assert(line and math.abs(line.a.X) == 4 and line.a.X == -line.b.X and line.a.Y == line.b.Y)
		assert(line.a.Z < -2 and line.a.Y < 1.5)
		assert(
			Rules.span(HERE, Vector3.new(1, 0, 0), corridor) == nil,
			"along the corridor there is nothing to tie it to"
		)
	end,
	["walking and crawling pull it, jumping over and walking past don't"] = function()
		local line = { a = Vector3.new(-4, 0.9, 0), b = Vector3.new(4, 0.9, 0) }
		local function go(x: number, y: number, from: number, to: number): boolean
			return Rules.pulled(line, Vector3.new(x, y, from), Vector3.new(x, y, to))
		end
		assert(go(0, 3, -1, 1) and go(3.5, 3, 1, -1) and go(0, 1, -0.2, 0.2))
		assert(not go(0, 4.5, -1, 1), "jumped")
		assert(not go(5, 3, -1, 1), "beside it")
		assert(not go(0, 3, 0.5, 2) and not go(0, 3, 1, 1))
		assert(not go(0, 14, -1, 1), "a floor higher")
	end,
	["a door can't hold one"] = function()
		local world, player = start()
		local door = instances.new("Part", "Leaf", instances.new("Model", "Door", world.workspace))
		door.Parent:AddTag("Door")
		world.wall = function(from: any, way: any)
			local at = corridor(from, way)
			return if at then { Position = at, Normal = Vector3.new(0, 1, 0), Instance = door } else nil
		end
		world.ask(player, "Tripwire", "wired")
		world.pass(Rules.SET + 1)
		assert(#world.tagged("Tripwire") == 0)
	end,
	["one is set up, hurts who walks in, and counts for who set it"] = function()
		local world, player, other, inventory = start()
		local died: any = nil
		world.load("Health").onDeath(function(_, death)
			died = death
		end)
		world.ask(player, "Tripwire", "wired")
		assert(world.last(player, "Tripwire")[2] == Rules.SET)
		assert(inventory.person(player).grids[1][1], "it is still in the pocket")
		world.pass(Rules.SET + 0.5)
		local wire = world.tagged("Tripwire")[1]
		assert(wire and #inventory.person(player).grids[1] == 0)
		local z = wire.CFrame.Position.Z
		move(world, player, Vector3.new(0, 3, z + 150))
		move(world, other, Vector3.new(0, 3, z + 1.5))
		assert(#world.tagged("Tripwire") == 1)
		move(world, other, Vector3.new(0, 3, z - 1.5))
		world.pass(1)
		assert(#world.tagged("Tripwire") == 0)
		assert(world.last(other, "GrenadeBang")[2] == "grenade_frag")
		local body = world.last(other, "HealthState")
		assert(died == nil or died.by == player.Character)
		assert(body or died, "nothing happened to them")
	end,
	["it can be taken down again, and walking off stops the work"] = function()
		local world, player, _, inventory = start()
		world.ask(player, "Tripwire", "wired")
		world.pass(1)
		move(world, player, Vector3.new(0, 3, 6))
		world.pass(Rules.SET)
		assert(#world.tagged("Tripwire") == 0 and #inventory.person(player).grids[1] == 1)
		world.pass(1)
		world.ask(player, "Tripwire", "wired")
		world.pass(Rules.SET + 0.5)
		local wire = world.tagged("Tripwire")[1]
		assert(wire)
		world.ask(player, "Tripwire", wire)
		world.pass(Rules.TAKE + 0.5)
		assert(#world.tagged("Tripwire") == 0)
		assert(Inventory.contains(inventory.person(player), "wired"))
		for _, bad in { "nothing", 5, {}, true, Vector3.zero } :: { any } do
			world.pass(1)
			world.ask(player, "Tripwire", bad)
		end
	end,
}
