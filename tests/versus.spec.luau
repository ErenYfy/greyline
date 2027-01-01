--!strict
-- Two players in a fight over a slow connection (server/Rewind, GunServer). The
-- numbers for whole fights come from tools/versus.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Vector3, CFrame = harness.Vector3, harness.CFrame

local EYE = Vector3.new(0, 1.6, 0)

-- A at the middle, B 40 studs in front of them. Both without armor.
local function start(pingA: number?, pingB: number?): any
	local world = Server.new()
	world.roll = 0.99
	world.boot({ Range = { build = function() end, hit = function() end } })
	local a, b = world.join(1, Vector3.new(0, 3, 0)), world.join(2, Vector3.new(0, 3, -40))
	a.ping, b.ping = pingA or 0.06, pingB or 0.06
	world.pass(1)
	local t: any = { world = world, a = a, b = b, hits = {} }
	t.guns, t.health, t.inventory =
		world.load("GunServer"), world.load("Health"), world.load("InventoryServer")
	for _, player in { a, b } do
		local parts = t.inventory.person(player).parts
		parts.armor, parts.helmet, parts.primary.durability = nil, nil, 100
		t.guns.refresh(player)
	end
	world.pass(0.4)
	t.guns.onHit(function(hit: any)
		table.insert(t.hits, hit)
	end)
	t.root = b.Character:FindFirstChild("HumanoidRootPart")
	return t
end

local function put(t: any, at: any)
	instances.move(t.b.Character, CFrame.new(at) * t.root.CFrame.Rotation)
	t.root.AssemblyLinearVelocity = Vector3.new(18, 0, 0)
end

-- B runs to the right for a second.
local function run(t: any)
	for i = 1, 60 do
		put(t, Vector3.new(i / 60 * 18 - 9, 3, -40))
		t.world.pass(1 / 60)
	end
end

local function fire(t: any, at: any, seen: any?)
	local from = Vector3.new(0, 4.6, -1.5)
	t.world.ask(t.a, "GunFire", from, (at - from).Unit, t.b.Character, seen)
end

local function hit(t: any): boolean
	t.world.pass(0.1)
	for _, each in t.hits do
		if each.result.Instance.Parent == t.b.Character then
			return true
		end
	end
	return false
end

return {
	["a shot at where a runner was drawn hits him"] = function()
		local t = start(0.15)
		run(t)
		local seen = t.root.Position - Vector3.new(18 * 0.25, 0, 0)
		fire(t, seen, seen)
		assert(hit(t), "went through the picture")
	end,
	["a bullet stays in somebody whose body is gone the moment it hits"] = function()
		local t = start()
		local punched = false
		local Punch = harness.shared("Guns/Punch")
		local through = Punch.through
		Punch.through = function()
			punched = true
			return nil
		end
		t.guns.onHit(function(hit: any)
			hit.result.Instance.Parent = nil
		end)
		fire(t, t.root.Position)
		t.world.pass(0.2)
		Punch.through = through
		assert(#t.hits == 1 and not punched, "looked for the way out of a body as if it was a wall")
	end,
	["and one at a place he left long ago doesn't"] = function()
		local t = start(0.15)
		run(t)
		local seen = t.root.Position - Vector3.new(18 * 0.6, 0, 0)
		fire(t, seen, seen)
		assert(not hit(t), "reached more than half a second back")
	end,
	["a good connection can't claim to have seen the others long ago"] = function()
		for _, case in { { ping = 0.03, back = 0.25 }, { ping = 0.25, back = 0.34 } } do
			local t = start(case.ping)
			run(t)
			local seen = t.root.Position - Vector3.new(18 * 0.33, 0, 0)
			local back = t.world.load("Rewind").back(t.a, t.b.Character, seen)
			assert(math.abs(back - case.back) < 0.04, `{back} s with {case.ping}`)
		end
	end,
	["nonsense for who and where is no error and gives nothing"] = function()
		local t = start()
		run(t)
		local far = Vector3.new(500, 3, -40)
		for _, seen in { far, Vector3.new(0 / 0, 0, 0), Vector3.new(math.huge, 0, 0), "here" } :: { any } do
			fire(t, Vector3.new(500, 3, -40), seen)
			t.world.pass(0.3)
		end
		t.world.ask(
			t.a,
			"GunFire",
			Vector3.new(0, 4.6, -1.5),
			Vector3.new(0, 0, -1),
			t.world,
			t.root.Position
		)
		assert(not hit(t))
	end,
	["whoever has been behind a wall for a quarter of a second is safe"] = function()
		for _, case in { { back = 0.12, safe = false }, { back = 0.32, safe = true } } do
			local t = start(0.25)
			run(t)
			-- A wall in front of everything he has run past in that time.
			local edge = t.root.Position.X - 18 * case.back + 1.2
			t.world.wall = function(from: any, move: any): any
				if move.Z == 0 or (from.Z + 30) * (from.Z + move.Z + 30) > 0 then
					return nil
				end
				local at = from + move * ((-30 - from.Z) / move.Z)
				return if at.X > edge * 30 / 40
					then { Position = at, Distance = (at - from).Magnitude }
					else nil
			end
			local seen = t.root.Position - Vector3.new(18 * case.back, 0, 0)
			fire(t, seen, seen)
			assert(hit(t) ~= case.safe, `{case.back} s back`)
		end
	end,
	["a body that is gone stops no bullet, not even at once"] = function()
		local t = start()
		t.world.pass(0.5)
		local rewind, body = t.world.load("Rewind"), t.b.Character
		local from, move = t.root.Position + Vector3.new(0, 0, 20), Vector3.new(0, 0, -40)
		assert(rewind.cast(t.a.Character, from, from, move, 0.1, {}), "missed him while he was there")
		body:Destroy()
		assert(rewind.cast(t.a.Character, from, from, move, 0.1, {}) == nil, "hit what is gone")
	end,
	["nothing hangs in the air over somebody who lies down"] = function()
		local t = start()
		-- What the pose does in Roblox: all of it on the ground but the root part.
		for _, part in t.b.Character:GetChildren() do
			if part:IsA("BasePart") and part ~= t.root then
				part.CFrame = CFrame.new(0, 0.5, -40)
			end
		end
		t.world.pass(1.5)
		fire(t, t.root.Position + Vector3.new(0, 0.6, 0), t.root.Position)
		assert(not hit(t), "hit the chest of nobody")
	end,
	["a head coming out from behind a corner is where the others draw it"] = function()
		local t = start()
		local rewind = t.world.load("Rewind")
		local head = t.b.Character:FindFirstChild("Head")
		local before = head.Position
		head.CFrame = CFrame.new(1.8, 0, 0) * head.CFrame
		head.Position = head.CFrame.Position
		t.world.pass(0.07)
		local move = Vector3.new(0, 0, -60)
		local function met(at: any): boolean
			local from = at - move / 2
			local found = rewind.cast(t.a.Character, from, from, move, 0, {})
			return found ~= nil and found.Instance == head
		end
		assert(met(before:Lerp(head.Position, 0.45)), "not on the way there")
		t.world.pass(0.6)
		assert(met(head.Position), "never got there")
	end,
	["a cheater who sends his head away is still hit where it belongs"] = function()
		local t = start()
		local rewind = t.world.load("Rewind")
		local head = t.b.Character:FindFirstChild("Head")
		t.world.pass(0.5)
		local before = head.Position
		head.CFrame = CFrame.new(0, 500, 0) * head.CFrame
		head.Position = head.CFrame.Position
		t.world.pass(1)
		local move = Vector3.new(0, 0, -60)
		local from = before - move / 2
		local found = rewind.cast(t.a.Character, from, from, move, 0, {})
		assert(found and found.Instance == head)
	end,
	["both fall when both had fired before they knew"] = function()
		local t = start(0.06, 0.15)
		local from = Vector3.new(0, 4.6, -38.5)
		fire(t, t.root.Position + EYE, t.root.Position)
		t.world.pass(0.08)
		assert(not t.health.alive(t.b.Character), "still stands")
		t.world.ask(t.b, "GunFire", from, Vector3.new(0, 0, 1), t.a.Character, Vector3.new(0, 3, 0))
		t.world.pass(0.1)
		assert(not t.health.alive(t.a.Character), "the slower one's shot was thrown away")
	end,
	["but nobody shoots back from the dead"] = function()
		for _, ping in { 0.03, 5 } do
			local t = start(0.06, ping)
			fire(t, t.root.Position + EYE, t.root.Position)
			t.world.pass(if ping > 1 then 0.22 else 0.12)
			assert(not t.health.alive(t.b.Character), "still stands")
			local from = Vector3.new(0, 4.6, -38.5)
			t.world.ask(t.b, "GunFire", from, Vector3.new(0, 0, 1), t.a.Character, Vector3.new(0, 3, 0))
			t.world.pass(0.1)
			assert(t.health.alive(t.a.Character), `after too long with {ping} s`)
		end
	end,
	["rounds that come in a bunch all go, as fast as the gun fires and no faster"] = function()
		local t = start(0.25)
		local gun = t.inventory.person(t.a).parts.primary
		local round = gun.chamber or gun.parts.magazine.rounds[1]
		for i = 1, 20 do
			gun.parts.magazine.rounds[i] = round
		end
		gun.chamber = round
		t.guns.refresh(t.a)
		t.world.pass(0.4)
		local times = {}
		t.guns.onShot(function()
			table.insert(times, t.world.now)
		end)
		local item = harness.shared("Items").get(gun.id)
		local every = 60 / harness.shared("Guns").get(item.gun).rpm
		for _ = 1, 6 do
			t.world.ask(t.a, "GunFire", Vector3.new(0, 4.6, -1.5), Vector3.new(0, 0, -1))
		end
		t.world.pass(1)
		assert(#times == 6, `{#times} of 6`)
		assert(times[6] - times[1] > every * 5 - 0.15, `all in {times[6] - times[1]} s`)
		-- The same, but whoever sent it stands behind a wall by then.
		table.clear(times)
		for _ = 1, 8 do
			t.world.ask(t.a, "GunFire", Vector3.new(0, 4.6, -1.5), Vector3.new(0, 0, -1))
		end
		t.world.wall = function(from: any, move: any): any
			return { Position = from + move / 2, Distance = move.Magnitude / 2 }
		end
		t.world.pass(1)
		assert(#times < 6, `{#times} out of cover`)
	end,
}
