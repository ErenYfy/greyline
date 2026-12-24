--!strict
-- The whole raid server with enemies in it: they appear, walk, see, shoot real
-- bullets that hurt, die and leave their things. Only physics is made up.
local arena = require("./arena")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

type Block = { low: any, high: any, thing: any }

local FLAT = Vector3.new(1, 0, 1)

local function block(name: string, low: any, high: any): Block
	return { low = low, high = high, thing = instances.new("Part", name) }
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

local function marker(world: any, tag: string, at: any, attributes: { [string]: any })
	local part = instances.new("Part", tag, world.workspace)
	part.Position = at
	part:AddTag(tag)
	for name, value in attributes do
		part:SetAttribute(name, value)
	end
end

local function characters(world: any): { any }
	local list = {}
	for _, thing in world.workspace:GetChildren() do
		for _, model in if thing.ClassName == "Folder" then thing:GetChildren() else { thing } do
			if model.ClassName == "Model" then
				table.insert(list, model)
			end
		end
	end
	return list
end

-- A flat field with walls. Characters walk at their WalkSpeed towards their goal.
local function start(walls: { Block }, seed: number?): any
	local world = Server.new()
	world.dice = arena.random(seed or 5)
	local blocks = table.clone(walls)
	table.insert(blocks, block("Ground", Vector3.new(-900, -5, -900), Vector3.new(900, 0, 900)))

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

local function boot(world: any)
	world.boot({ Range = { build = function() end, hit = function() end } })
end

local function enemies(world: any): { any }
	local folder = world.workspace:FindFirstChild("Enemies")
	local list = {}
	for _, model in if folder then folder:GetChildren() else {} do
		if world.load("Health").alive(model) then
			table.insert(list, model)
		end
	end
	return list
end

local function patrols(world: any, zone: string, around: any)
	for _, off in { { 30, 0 }, { 0, 30 }, { -30, 0 }, { 0, -30 } } do
		marker(world, "EnemyPatrol", around + Vector3.new(off[1], 0, off[2]), { Zone = zone })
	end
end

local function wound(world: any, model: any, by: any, times: number)
	for _ = 1, times do
		world
			.load("Health")
			.damage(model, "thorax", { damage = 60, penetration = 60, armorDamage = 0.4, by = by })
	end
end

local function put(world: any, player: any, at: any)
	instances.move(player.Character, CFrame.new(at))
	world.load("Characters").moved(player, at)
end

-- One spawn point, one player far enough away, and time for the first wave.
local function raid(playerAt: any, enemyAt: any, walls: { Block }?, seed: number?): (any, any)
	local world = start(walls or {}, seed)
	marker(world, "EnemySpawn", enemyAt, { Zone = "Yard", Danger = 0.9 })
	patrols(world, "Yard", enemyAt)
	boot(world)
	local player = world.join(1, playerAt)
	world.pass(1.5)
	return world, player
end

return {
	["a raid without marked places has no enemies and no errors"] = function()
		local world = start({})
		boot(world)
		world.join(1, Vector3.new(0, 3, 0))
		world.pass(3)
		assert(#enemies(world) == 0)
	end,
	["groups arrive away from players, armed, and walk about"] = function()
		local world = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(12)
		local all = enemies(world)
		assert(#all == 8, `{#all} enemies for one player`)
		local before = {}
		for i, model in all do
			assert(model:GetAttribute("Holding") == "ar556_sentry" and model:GetAttribute("Low"))
			assert(model:FindFirstChild("HeldGun"), "no gun in its hands")
			assert(string.find(model:GetAttribute("Worn"), "uniform_drifter"), "no clothes")
			before[i] = model.PrimaryPart.Position
		end
		world.pass(15)
		local moved = 0
		for i, model in all do
			moved += if (model.PrimaryPart.Position - before[i]).Magnitude > 5 then 1 else 0
		end
		assert(moved >= 4, `only {moved} walked`)
	end,
	["nobody appears next to a player or in their view"] = function()
		local world = raid(Vector3.new(0, 3, 0), Vector3.new(100, 0, 0))
		world.pass(10)
		assert(#enemies(world) == 0, "too close")
		local open = raid(Vector3.new(0, 3, 0), Vector3.new(300, 0, 0))
		open.pass(10)
		assert(#enemies(open) == 0, "in plain sight")
		local wall = block("Wall", Vector3.new(148, 0, -200), Vector3.new(152, 20, 200))
		local hidden = raid(Vector3.new(0, 3, 0), Vector3.new(300, 0, 0), { wall })
		hidden.pass(10)
		assert(#enemies(hidden) > 0, "nobody behind the wall either")
	end,
	["an enemy that sees a player shoots them dead with real bullets"] = function()
		local wall = block("Wall", Vector3.new(148, 0, -20), Vector3.new(152, 20, 20))
		local world, player = raid(Vector3.new(0, 3, 0), Vector3.new(260, 0, 0), { wall })
		world.pass(6)
		assert(#enemies(world) > 0)
		-- Steps out right in front of them.
		local first = enemies(world)[1]
		local corpse = player.Character
		put(world, player, first.PrimaryPart.Position + Vector3.new(0, 0, 60))
		local killer: any = nil
		world.load("Health").onDeath(function(character, death)
			if character == corpse then
				killer = death.by
			end
		end)
		for _ = 1, 60 do
			world.pass(0.5)
			if killer then
				break
			end
		end
		assert(killer and killer:GetAttribute("Enemy") == "drifter", "the player lived")
		local shots = 0
		for _, message in world.sent do
			shots += if message.name == "GunFire" then 1 else 0
		end
		assert(shots >= 2 and shots < 400, `{shots} shots`)
	end,
	["a dead enemy leaves its things and stops thinking"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(5)
		local model = enemies(world)[1]
		local at = model.PrimaryPart.Position
		wound(world, model, player.Character, 4)
		assert(
			not world.load("Health").alive(model) and model:FindFirstChild("HumanoidRootPart"):HasTag("Loot")
		)
		assert(model.Parent.Name == "Bodies")
		world.pass(3)
		assert((model.PrimaryPart.Position - at).Magnitude < 0.01, "a dead man walks")
		-- The player can search it from next to it, and take the gun.
		instances.move(player.Character, CFrame.new(at + Vector3.new(3, 0, 0)))
		world.load("Characters").moved(player, at + Vector3.new(3, 0, 0))
		player.Character:SetAttribute("SkillSearch", 0.02)
		local uid = model:FindFirstChild("HumanoidRootPart"):GetAttribute("Root")
		world.ask(player, "InventoryAsk", "look", uid)
		-- A friend of the dead one may come and shoot, so look only as long as it takes.
		local gun: any = nil
		for _ = 1, 20 do
			world.pass(0.05)
			for _, message in world.sent do
				local seen = message.name == "InventoryRoot" and message.args[1] == uid and message.args[2]
				gun = gun or (seen and seen.parts.primary)
			end
			if gun then
				break
			end
		end
		assert(gun and gun.id == "ar556_sentry")
	end,
	["being shot from far away wakes them all up and friends hear it"] = function()
		local world, player = raid(Vector3.new(-300, 3, 0), Vector3.new(250, 0, 0), {
			block("Wall", Vector3.new(-52, 0, -200), Vector3.new(-48, 20, 200)),
		})
		world.pass(5)
		local hit = enemies(world)[1]
		wound(world, hit, player.Character, 1)
		world.pass(1.5)
		local doing = hit:GetAttribute("Doing")
		assert(doing ~= "patrol" and doing ~= "follow", `it just goes on: {doing}`)
	end,
	["they run from grenades and are blinded by flashes"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(5)
		put(world, player, Vector3.new(-150, 3, 0)) -- near enough for them to think quickly
		world.pass(1.2)
		local model = enemies(world)[1]
		local grenades = world.load("Grenades")
		local at = model.PrimaryPart.Position
		grenades.throw(model, "grenade_frag", at + Vector3.new(4, 0, 0), Vector3.zero)
		world.pass(2)
		assert(model:GetAttribute("Doing") == "dodge", model:GetAttribute("Doing"))
		assert((model.PrimaryPart.Position - at).Magnitude > 12)
		world.pass(4)
		assert(model:GetAttribute("Doing") ~= "dodge" and world.load("Health").alive(model))
		local head = model:FindFirstChild("Head").Position
		grenades.throw(player.Character, "grenade_flash", head + Vector3.new(6, 0, 0), Vector3.zero)
		grenades.throw(player.Character, "grenade_flash", head - Vector3.new(6, 0, 0), Vector3.zero)
		world.pass(2.2)
		assert(model:GetAttribute("Doing") == "blind", model:GetAttribute("Doing"))
	end,
	["they throw the grenades they carry, one at a time"] = function()
		local drifter = harness.shared("Ai/Kinds").get("drifter")
		local usual = drifter.grenades
		drifter.grenades = { 3, 3 }
		local wall = block("Wall", Vector3.new(148, 0, -20), Vector3.new(152, 20, 20))
		local thrown, acted = 0, false
		for seed = 1, 3 do
			local world, player = raid(Vector3.new(0, 3, 0), Vector3.new(260, 0, 0), { wall }, seed)
			world.pass(6)
			local first = enemies(world)[1]
			-- Shot at from behind the wall, then nobody to be seen.
			put(world, player, Vector3.new(140, 3, 0))
			for _, model in enemies(world) do
				world
					.load("Health")
					.damage(
						model,
						"leftArm",
						{ damage = 5, penetration = 60, armorDamage = 0, by = player.Character }
					)
			end
			for _ = 1, 150 do
				world.pass(0.2)
				for _, model in enemies(world) do
					acted = acted or string.find(model:GetAttribute("Act") or "", "^pull grenade") ~= nil
				end
			end
			assert(first)
			for _, message in world.sent do
				thrown += if message.name == "GrenadeFly" then 1 else 0
			end
		end
		drifter.grenades = usual
		assert(thrown > 0 and thrown < 30 and acted, `{thrown} thrown, {acted}`)
	end,
	["they patch themselves up"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(5)
		local health = world.load("Health")
		local model = enemies(world)[1]
		for _, zone in { "stomach", "leftArm", "rightArm", "leftLeg", "rightLeg" } do
			health.damage(model, zone, { damage = 55, penetration = 60, armorDamage = 0.4, by = nil })
		end
		assert(health.alive(model), "that should not kill")
		local before = health.condition(model).health
		instances.move(player.Character, CFrame.new(-800, 3, 0))
		world.pass(20)
		assert(health.condition(model).health > before + 0.1, `{before} to {health.condition(model).health}`)
	end,
	["a crouched soldier sinks and gets up again, feet on the ground"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		local character = player.Character
		local root = character:FindFirstChild("LowerTorso"):FindFirstChild("Root")
		local knee = character:FindFirstChild("LeftLowerLeg"):FindFirstChild("LeftKnee")
		local up, straight = root.C0, knee.C0
		world.ask(player, "Stance", "crouch", 0)
		assert(up.Y - root.C0.Y > 1 and knee.C0 ~= straight)
		world.ask(player, "Stance", "stand", 0)
		assert(root.C0 == up and knee.C0 == straight)
	end,
	["lying down and leaning are seen by others, nonsense isn't"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		local character = player.Character
		local root = character:FindFirstChild("LowerTorso"):FindFirstChild("Root")
		local up = root.C0
		world.ask(player, "Stance", "stand", 1)
		assert(character:GetAttribute("Lean") == 1 and not character:GetAttribute("Crouched"))
		world.ask(player, "Stance", "prone", 1)
		assert(character:GetAttribute("Prone") and character:GetAttribute("Crouched"))
		assert(character:GetAttribute("Lean") == 0 and root.C0.LookVector.Y < -0.99, "not lying down")
		for _, bad in { { "fly", 0 }, { "stand", 5 }, { "stand", 0 / 0 }, { true }, {} } :: { any } do
			world.ask(player, "Stance", bad[1], bad[2])
			assert(character:GetAttribute("Prone"))
		end
		world.ask(player, "Stance", "stand", 0)
		assert(root.C0 == up and not character:GetAttribute("Prone"))
	end,
	["others see how deep a crouch is and a step to the side"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		local character = player.Character
		local root = character:FindFirstChild("LowerTorso"):FindFirstChild("Root")
		local up = root.C0
		world.ask(player, "Stance", "crouch", 0, 1, 0)
		local low = root.C0.Y
		world.ask(player, "Stance", "crouch", 0, 0.25, 0)
		assert(root.C0.Y < up.Y and root.C0.Y > low and not character:GetAttribute("Crouched"))
		for _, bad in { { 0, 0 }, { 2, 0 }, { 0 / 0, 0 }, { "deep", 0 }, { 1, 3 }, { 1, "left" } } :: { any } do
			world.ask(player, "Stance", "crouch", 0, bad[1], bad[2])
			assert(character:GetAttribute("CrouchDepth") == 0.25)
		end
		world.ask(player, "Stance", "stand", 0, 1, 1)
		assert(root.C0.X - up.X > 1 and root.C0.Y == up.Y, "no step to the right")
		world.ask(player, "Stance", "stand", 0, 1, 0)
		assert(root.C0 == up)
	end,
	["looking up is checked before others see it"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		for _, nonsense in { 0 / 0, 1e9, "up", {} } :: { any } do
			world.ask(player, "Look", nonsense)
			assert(player.Character:GetAttribute("Pitch") == nil)
		end
		world.ask(player, "Look", 40)
		assert(player.Character:GetAttribute("Pitch") == 40)
	end,
}
