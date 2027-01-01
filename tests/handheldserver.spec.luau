--!strict
-- Throwing and swinging on the whole raid server with fake players.
local harness = require("./harness")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Vector3 = harness.Vector3

local Grenades = harness.shared("Grenades")
local PULLED = Grenades.PULL + 0.1 -- seconds until the pin is out

local HERE = Vector3.new(0, 3, 0)
local FORWARD = Vector3.new(0, 0, -1)

-- What a ray meets first: the ground, a wall, or a part of somebody.
local function rays(world: any): any
	return function(from: any, move: any, params: any): any
		local best, found = 1, nil
		local function box(low: any, high: any, instance: any)
			local enter, leave, normal = 0, 1, nil
			for _, axis in { "X", "Y", "Z" } do
				local a, d = from[axis], move[axis]
				if math.abs(d) < 1e-9 then
					if a < low[axis] or a > high[axis] then
						return
					end
				else
					local t1, t2 = (low[axis] - a) / d, (high[axis] - a) / d
					if math.min(t1, t2) > enter then
						enter = math.min(t1, t2)
						local side = if d > 0 then -1 else 1
						normal = Vector3.new(
							if axis == "X" then side else 0,
							if axis == "Y" then side else 0,
							if axis == "Z" then side else 0
						)
					end
					leave = math.min(leave, math.max(t1, t2))
				end
			end
			-- Like the engine, a ray that starts inside doesn't hit.
			if normal and enter <= leave and enter < best then
				best = enter
				found = { Instance = instance, Position = from + move * enter, Normal = normal }
			end
		end
		box(Vector3.new(-500, -5, -500), Vector3.new(500, 0, 500), world.ground)
		if world.cover then
			box(world.cover[1], world.cover[2], world.ground)
		end
		if not (params and params.CollisionGroup == "Debris") then
			local skip = params and params.FilterDescendantsInstances or {}
			for _, player in world.players do
				local character = player.Character
				if character and character.Parent and not table.find(skip, character) then
					for _, part in character:GetChildren() do
						if part.ClassName == "Part" and part.Position and part.Name ~= "HumanoidRootPart" then
							box(part.Position - part.Size / 2, part.Position + part.Size / 2, part)
						end
					end
				end
			end
		end
		return found
	end
end

local function start(): (any, any, any)
	local world = Server.new()
	world.roll = 0.99
	world.boot({ Range = { build = function() end, hit = function() end } })
	world.ground = {
		Name = "Ground",
		Parent = nil,
		FindFirstAncestorOfClass = function() end,
		GetAttribute = function() end,
	}
	world.wall = rays(world)
	local player = world.join(1, HERE)
	world.pass(0.3)
	local deaths = {}
	world.load("Health").onDeath(function(character, death)
		table.insert(deaths, { character = character, death = death })
	end)
	world.deaths = deaths
	return world, player, world.load("InventoryServer").person(player)
end

local function pocket(person: any, ids: { string })
	for _, grid in person.grids do
		table.clear(grid)
	end
	for i, id in ids do
		assert(Inventory.stow(person, Inventory.new(id, `{id}_{i}`)) == nil, `no room for {id}`)
	end
end

local function throw(world: any, player: any, direction: any, toss: boolean?)
	world.ask(player, "GrenadePull")
	world.pass(PULLED)
	world.ask(player, "GrenadeThrow", direction, toss == true)
end

local function body(world: any, player: any): any
	return world.last(player, "HealthState")[1]
end

local function arm(person: any, id: string)
	person.parts.melee = Inventory.new(id, "blade")
end

return {
	["a frag leaves the pockets, flies, and kills who stands next to it"] = function()
		local world, player, person = start()
		pocket(person, { "grenade_frag" })
		throw(world, player, FORWARD)
		assert(not Inventory.contains(person, "grenade_frag_1"))
		local fly = world.last(player, "GrenadeFly")
		assert(fly and fly[2] == "grenade_frag" and fly[4].Magnitude > 60)
		world.pass(3.8)
		assert(world.last(player, "GrenadeBang") == nil, "too early")
		-- Someone walks up to where it lies.
		local victim = world.join(2, Vector3.new(0, 3, -95))
		world.pass(0.15)
		local at = nil
		world.load("Grenades").onBang(function(kind, position, by)
			at = { kind, position, by }
		end)
		world.pass(0.2)
		assert(at and at[1] == "frag" and at[3] == player.Character)
		assert(world.last(player, "GrenadeBang")[3] == at[2])
		assert(victim)
	end,
	["a frag kills close by and leaves people behind cover alone"] = function()
		local world, player = start()
		local victim, hidden = world.join(2, Vector3.new(0, 3, -40)), world.join(3, Vector3.new(0, 3, -52))
		world.pass(0.3)
		world.cover = { Vector3.new(-20, 0, -49), Vector3.new(20, 12, -48) }
		local soldier = victim.Character
		world.load("Grenades").throw(player.Character, "grenade_frag", Vector3.new(0, 1, -44), Vector3.zero)
		world.pass(4.1)
		assert(#world.deaths == 1 and world.deaths[1].character == soldier, `{#world.deaths} deaths`)
		local death = world.deaths[1].death
		assert(death.cause == "blast" and death.by == player.Character)
		assert(death.weapon == "Fragmentation grenade" and world.last(victim, "HealthDied")[1] == "blast")
		assert(body(world, hidden).parts.thorax.hp == 90, "hurt through a wall")
	end,
	["far away a frag only wounds"] = function()
		local world, player = start()
		world.join(2, Vector3.new(0, 3, -60))
		world.pass(0.3)
		world.load("Grenades").throw(player.Character, "grenade_frag", Vector3.new(0, 1, -30), Vector3.zero)
		world.roll = 0
		world.pass(4.1)
		assert(#world.deaths == 0, "killed at eight metres with one piece each")
	end,
	["throwing too early or without a grenade does nothing"] = function()
		local world, player, person = start()
		pocket(person, {})
		throw(world, player, FORWARD)
		assert(world.last(player, "GrenadePick")[2] == 0 and world.last(player, "GrenadeFly") == nil)
		pocket(person, { "grenade_flash" })
		world.ask(player, "GrenadePull")
		world.ask(player, "GrenadeThrow", FORWARD, false)
		assert(world.last(player, "GrenadeFly") == nil, "thrown with the pin in")
		world.pass(PULLED)
		for _, nonsense in { "up", Vector3.zero, Vector3.new(0 / 0, 0, 0), Vector3.new(0, 900, 0) } :: { any } do
			world.ask(player, "GrenadeThrow", nonsense, false)
			assert(world.last(player, "GrenadeFly") == nil, "took nonsense")
		end
		world.ask(player, "GrenadeThrow", FORWARD, false)
		assert(world.last(player, "GrenadeFly"))
	end,
	["whoever dies with the pin out drops it live"] = function()
		local world, player, person = start()
		pocket(person, { "grenade_frag" })
		world.ask(player, "GrenadePull")
		world.pass(1)
		local soldier = player.Character
		player.humanoid.Health = 0
		local fly = world.last(player, "GrenadeFly")
		assert(fly and fly[4].Magnitude == 0, "nothing dropped")
		assert(soldier:GetAttribute("HandsBusy") == nil)
		world.pass(4.1)
		assert(world.last(player, "GrenadeBang"))
		-- The next life has free hands.
		world.ask(player, "RaidLeave")
		world.pass(5)
		assert(player.Character:GetAttribute("HandsBusy") == nil)
	end,
	["a flare burns in the hand, flies and is a lamp where it lies"] = function()
		local world, player, person = start()
		pocket(person, { "light_flare" })
		local kind = Grenades.get("light_flare")
		local heard = {}
		world.load("Grenades").onBang(function(sort, position)
			table.insert(heard, { sort = sort, at = position })
		end)
		world.ask(player, "GrenadePull")
		world.pass(kind.ready * 0.5)
		assert(not player.Character:GetAttribute("HoldsLight"), "burns before it's struck")
		world.pass(kind.ready * 0.4)
		assert(player.Character:GetAttribute("HoldsLight"), "nobody sees who holds it")
		world.ask(player, "GrenadeThrow", FORWARD, true)
		assert(world.last(player, "GrenadeFly") == nil, "thrown too early")
		world.pass(kind.ready * 0.2)
		world.ask(player, "GrenadeThrow", FORWARD, true)
		assert(world.last(player, "GrenadeFly")[2] == "light_flare")
		world.pass(0.1)
		assert(not player.Character:GetAttribute("HoldsLight"), "still in the hand")
		assert(#world.tagged("MapLamp") == 0, "a lamp while it flies")
		world.pass(8)
		local lamps = world.tagged("MapLamp")
		assert(#lamps == 1 and #heard == 1 and heard[1].sort == "flare", `{#lamps} lamps, {#heard} heard`)
		assert((lamps[1].Position - heard[1].at).Magnitude < 1 and lamps[1].Position.Z < -5)
		assert(#world.deaths == 0)
		world.pass(kind.light.seconds)
		assert(#world.tagged("MapLamp") == 0, "burns forever")
	end,
	["a flare nobody throws burns down in the hand"] = function()
		local world, player, person = start()
		pocket(person, { "light_flare" })
		local kind = Grenades.get("light_flare")
		world.ask(player, "GrenadePull")
		world.pass(kind.ready + kind.light.seconds + 1)
		assert(not player.Character:GetAttribute("HoldsLight"))
		assert(player.Character:GetAttribute("HandsBusy") == nil, "hands never free again")
		world.ask(player, "GrenadeThrow", FORWARD, false)
		assert(world.last(player, "GrenadeFly") == nil, "threw an empty one")
	end,
	["getting out with a burning flare leaves no light behind"] = function()
		local world, player, person = start()
		pocket(person, { "light_flare" })
		world.ask(player, "GrenadePull")
		world.pass(Grenades.get("light_flare").ready + 0.5)
		assert(#world.tagged("Lit") == 1)
		world.load("Characters").remove(player)
		world.pass(0.2)
		assert(#world.tagged("Lit") == 0, "it hangs in the air")
	end,
	["the key goes through the kinds someone carries"] = function()
		local world, player, person = start()
		pocket(person, { "grenade_smoke", "grenade_frag" })
		world.ask(player, "GrenadePick")
		local first = world.last(player, "GrenadePick")[1]
		world.ask(player, "GrenadePick")
		local second = world.last(player, "GrenadePick")[1]
		world.ask(player, "GrenadePick")
		assert(first ~= second and world.last(player, "GrenadePick")[1] == first)
		throw(world, player, FORWARD)
		assert(world.last(player, "GrenadeFly")[2] == first, "threw the other one")
	end,
	["a quick key picks one kind at once"] = function()
		local world, player, person = start()
		pocket(person, { "grenade_smoke", "grenade_frag" })
		for _, id in { "grenade_frag", "grenade_smoke", "grenade_smoke" } do
			world.ask(player, "GrenadePick", id)
			assert(world.last(player, "GrenadePick")[1] == id)
			world.pass(0.5)
		end
		world.ask(player, "GrenadePick", "nonsense")
		assert(world.last(player, "GrenadePick")[2] == 1)
	end,
	["smoke hides for the server too, then lifts"] = function()
		local world, player = start()
		local grenades = world.load("Grenades")
		grenades.throw(player.Character, "grenade_smoke", Vector3.new(0, 1, -30), Vector3.zero)
		local from, to = Vector3.new(0, 5, 0), Vector3.new(0, 5, -60)
		world.pass(1.7)
		assert(not grenades.smoked(from, to))
		world.pass(8)
		assert(grenades.smoked(from, to))
		world.pass(40)
		assert(not grenades.smoked(from, to))
	end,
	["a stab hits the one in front, once"] = function()
		local world, player, person = start()
		local victim = world.join(2, Vector3.new(0, 3, -2.6))
		world.pass(0.3)
		world.load("InventoryServer").person(victim).parts.armor = nil
		arm(person, "melee_k4")
		local down = Vector3.new(0, -0.45, -1).Unit
		world.ask(player, "MeleeSwing", true)
		assert(world.last(player, "MeleeSwing")[1] == "melee_k4" and world.last(player, "MeleeSwing")[2])
		world.ask(player, "MeleeStrike", down)
		assert(body(world, victim).parts.thorax.hp == 90, "landed before the arm was there")
		world.pass(0.35)
		world.ask(player, "MeleeStrike", down)
		local after = body(world, victim).parts.thorax.hp
		assert(after == 46, `thorax at {after}`)
		world.ask(player, "MeleeStrike", down)
		assert(body(world, victim).parts.thorax.hp == after, "one swing hit twice")
	end,
	["a blade doesn't reach far, and an empty slot can't swing"] = function()
		local world, player, person = start()
		local victim = world.join(2, Vector3.new(0, 3, -8))
		world.pass(0.3)
		person.parts.melee = nil
		world.ask(player, "MeleeSwing", false)
		assert(world.last(player, "MeleeSwing") == nil)
		arm(person, "melee_cane")
		world.ask(player, "MeleeSwing", false)
		world.pass(0.4)
		world.ask(player, "MeleeStrike", FORWARD)
		assert(body(world, victim).parts.thorax.hp == 90 and body(world, victim).parts.head.hp == 35)
	end,
	["no shooting, treating or throwing in the middle of a swing"] = function()
		local world, player, person = start()
		pocket(person, { "grenade_frag" })
		arm(person, "melee_ram30")
		world.ask(player, "MeleeSwing", false)
		assert(player.Character:GetAttribute("HandsBusy") == "melee")
		world.ask(player, "GrenadePull")
		assert(world.last(player, "GrenadePull") == nil and Inventory.contains(person, "grenade_frag_1"))
		local sent = #world.sent
		world.ask(player, "GunFire", Vector3.new(0, 4, -1), FORWARD)
		assert(#world.sent == sent, "the gun fired")
		world.pass(1)
		assert(player.Character:GetAttribute("HandsBusy") == nil)
		world.ask(player, "GrenadePull")
		assert(world.last(player, "GrenadePull")[1] == "grenade_frag")
	end,
	["others are told what the hands do"] = function()
		local world, player, person = start()
		pocket(person, { "grenade_frag" })
		arm(person, "melee_k4")
		local soldier = player.Character
		world.ask(player, "MeleeSwing", true)
		assert(soldier:GetAttribute("Act") == "heavy melee_k4")
		world.pass(1.2)
		assert(soldier:GetAttribute("Act") == nil)
		world.ask(player, "GrenadePull")
		assert(soldier:GetAttribute("Act") == "pull grenade_frag")
		world.pass(PULLED)
		world.ask(player, "GrenadeThrow", FORWARD, true)
		assert(soldier:GetAttribute("Act") == "toss")
		world.pass(0.6)
		assert(soldier:GetAttribute("Act") == nil)
	end,
	["sprinting carries the gun low"] = function()
		local world, player = start()
		local root = player.Character:FindFirstChild("HumanoidRootPart")
		root.AssemblyLinearVelocity = Vector3.new(0, 0, -18)
		world.pass(0.3)
		assert(player.Character:GetAttribute("Low") == true)
		root.AssemblyLinearVelocity = Vector3.new(0, -40, -11)
		world.pass(0.3)
		assert(player.Character:GetAttribute("Low") == nil)
	end,
	["those close by hear what a blow landed on"] = function()
		local world, player, person = start()
		local victim = world.join(2, Vector3.new(0, 3, -2.6))
		local away = world.join(3, Vector3.new(0, 3, -300))
		world.pass(0.3)
		world.load("InventoryServer").person(victim).parts.armor = nil
		arm(person, "melee_k4")
		world.ask(player, "MeleeSwing", false)
		world.pass(0.25)
		world.ask(player, "MeleeStrike", Vector3.new(0, -0.45, -1).Unit)
		assert(world.last(player, "HitHeard")[1] == "stab" and world.last(victim, "HitHeard"))
		assert(world.last(away, "HitHeard") == nil)
	end,
}
