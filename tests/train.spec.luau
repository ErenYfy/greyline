--!strict
-- The army train: when it comes, who gets out with it, who is run over, and what
-- it tells whom.
local harness = require("./harness")
local instances = require("./instances")
local Extracts = harness.shared("Raid/Extracts")
local HudLayout = harness.shared("Raid/HudLayout")
local Rules = harness.shared("Raid/Rules")
local Server = require("./server")
local Train = harness.shared("Raid/Train")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local AT, SIZE = Vector3.new(200, 7, 0), Vector3.new(32, 16, 8.4)

-- `roll` is what every dice shows: 0 and the train comes as early as it can.
local function start(roll: number?, bare: boolean?): any
	local world = Server.new()
	world.roll = roll or 0
	local function part(tag: string, at: any, size: any): any
		local new = instances.new("Part", tag, world.workspace)
		new.CFrame, new.Position, new.Size = CFrame.new(at), at, size
		new:AddTag(tag)
		return new
	end
	part("PlayerSpawn", Vector3.new(0, 0, -200), Vector3.new(20, 14, 20))
	part("PlayerSpawn", Vector3.new(0, 0, 200), Vector3.new(20, 14, 20))
	local zone = part("Extract", AT, SIZE)
	zone:SetAttribute("Id", "army_train")
	local model = instances.new("Model", "Wagon", world.workspace)
	if not bare then
		model:AddTag("ArmyTrain")
	end
	local folder = instances.new("Folder", "Solid", model)
	local floor = instances.new("Part", "Floor", folder)
	floor.CFrame, floor.Position, floor.Size = CFrame.new(AT), AT, Vector3.new(32, 1, 8)
	world.boot({ Range = { build = function() end, hit = function() end } })
	local s: any = { world = world, zone = zone, a = world.join(1), b = world.join(2), heard = {} }
	world.pass(0.5)
	local ai = world.load("Ai")
	local real = ai.hear
	ai.hear = function(at: any, loud: number, by: any)
		table.insert(s.heard, loud)
		real(at, loud, by)
	end
	s.plan = world.load("RaidFlow").train()
	return s
end

local function stand(s: any, player: any, at: any)
	player.Character:PivotTo(CFrame.new(at))
	s.world.load("Characters").moved(player, at)
end

-- Goes on to this time of the raid, in big steps.
local function to(s: any, time: number)
	s.world.frame = 0.1
	s.world.pass(time - s.world.workspace:GetServerTimeNow())
end

local function solid(s: any): any
	return s.world.workspace:FindFirstChild("ArmyTrain")
end

return {
	["it comes in half of the raids, never too late to leave again"] = function()
		local seed, times, comes = 7, {}, 0
		local function dice(): number
			seed = (seed * 16807) % 2147483647
			return seed / 2147483647
		end
		for _ = 1, 2000 do
			local plan = Train.plan(1000, dice)
			if plan then
				comes += 1
				table.insert(times, plan.stands)
				assert(plan.leaves + Train.GOES < 1000 + Rules.LENGTH - 120, "the raid is over before")
				assert(plan.stands - Train.CALLS > 1000 + 9 * 60)
			end
		end
		assert(comes > 900 and comes < 1100, comes)
		table.sort(times)
		assert(times[#times] - times[1] > 12 * 60, "easy to guess")
	end,
	["it slows down to a stop where it should, and leaves the way it came"] = function()
		local plan = { stands = 100, leaves = 340 }
		assert(Train.away(plan, 100 - Train.ROLLS - 1) == nil and Train.away(plan, 60) == nil)
		local last, fast = math.huge, 0
		for t = 100 - Train.ROLLS, 100, 0.05 do
			local away, speed = Train.away(plan, t)
			assert(away <= last + 1e-6 and away >= 0, "rolls back")
			assert(last == math.huge or last - away < 32 * 0.05 + 0.01, "jumps")
			last, fast = away, math.max(fast, speed)
		end
		assert(last < 0.01 and fast > 25)
		assert(Train.away(plan, 200) == 0 and Train.away(plan, 340) == 0)
		last = 0
		for t = 340, 340 + Train.PULLS + Train.GOES, 0.05 do
			local away = Train.away(plan, t)
			assert(away >= last and away - last < 3, "jumps")
			last = away
		end
		assert(last > 280 and Train.away(plan, 400) == nil)
	end,
	["whoever is on board when it leaves is out, and nobody else"] = function()
		local s = start()
		local world, plan = s.world, s.plan
		assert(plan, "no train")
		-- Where it will stand is only a track.
		stand(s, s.a, AT)
		world.pass(1)
		assert(world.last(s.a, "RaidExit") == nil, "told before there is a train")
		stand(s, s.a, Vector3.new(0, 3, -200))
		to(s, plan.stands + 1)
		assert(solid(s), "nothing to stand on")
		stand(s, s.a, AT)
		stand(s, s.b, AT + Vector3.new(0, -4, 12)) -- beside it
		world.pass(1)
		local told = world.last(s.a, "RaidExit")[1]
		assert(told.id == "army_train" and told.status == "open" and told.leaveAt == nil, "knows when")
		to(s, plan.leaves - Train.WHISTLE + 1)
		assert(math.abs(world.last(s.a, "RaidExit")[1].leaveAt - plan.leaves) < 0.01)
		assert(world.last(s.a, "RaidResult") == nil)
		to(s, plan.leaves + 1)
		local result = world.last(s.a, "RaidResult")[1]
		assert(result.outcome == "extracted" and result.exitId == "army_train")
		assert(solid(s) == nil, "its floor is still there")
		to(s, plan.leaves + Train.GOES + 5)
		assert(world.last(s.b, "RaidResult") == nil and s.b.humanoid.Health > 0, "hurt beside the track")
		-- And it doesn't come back.
		stand(s, s.b, AT)
		world.pass(3)
		local exit = world.last(s.b, "RaidExit")
		assert(exit == nil or exit[1] == nil)
	end,
	["whoever is on board gets out, also when the server stalls as it leaves"] = function()
		for _, stall in { 0.3, 0.7, 2, 4 } do
			local s = start()
			to(s, s.plan.stands + 5)
			stand(s, s.a, AT)
			to(s, s.plan.leaves - 0.1)
			s.world.frame = stall
			s.world.pass(stall)
			s.world.frame = 0.1
			s.world.pass(1)
			local result = s.world.last(s.a, "RaidResult")
			assert(result and result[1].outcome == "extracted", `left behind after {stall} s`)
		end
	end,
	["getting off in time keeps you in the raid"] = function()
		local s = start()
		to(s, s.plan.stands + 5)
		stand(s, s.a, AT)
		to(s, s.plan.leaves - 1)
		stand(s, s.a, AT + Vector3.new(0, -4, 12))
		s.world.pass(10)
		assert(s.world.last(s.a, "RaidResult") == nil and s.a.humanoid.Health > 0)
		assert(s.world.last(s.a, "RaidExit")[1] == nil, "still counts down")
	end,
	["whoever stands on the track is run over, coming and going"] = function()
		local s = start()
		local world, plan = s.world, s.plan
		stand(s, s.a, Vector3.new(110, 1, 0)) -- the engine gets there last
		to(s, plan.stands - Train.ROLLS - 1)
		assert(s.a.humanoid.Health > 0)
		to(s, plan.stands + 0.5)
		assert(s.a.humanoid.Health <= 0 and s.b.humanoid.Health > 0)
		assert(world.last(s.a, "HealthDied")[1] == "train", "of what?")
		assert(harness.shared("Health/Cause").words("train") ~= "")
		stand(s, s.b, Vector3.new(60, 1, 0))
		to(s, plan.leaves)
		assert(s.b.humanoid.Health > 0)
		to(s, plan.leaves + Train.GOES)
		assert(s.b.humanoid.Health <= 0)
	end,
	["a client learns when it comes and goes only once it can be heard"] = function()
		local s = start()
		local zone, plan = s.zone, s.plan
		to(s, plan.stands - Train.CALLS - 1)
		assert(zone:GetAttribute("Comes") == nil and zone:GetAttribute("Leaves") == nil and #s.heard == 0)
		to(s, plan.stands - 1)
		assert(zone:GetAttribute("Comes") == plan.stands and zone:GetAttribute("Leaves") == nil)
		to(s, plan.stands + 1)
		assert(s.heard[1] == Train.LOUD, "no enemy hears it")
		assert(string.find(s.world.last(s.a, "ProgressNews")[1], "train"))
		to(s, plan.leaves - Train.WHISTLE + 1)
		assert(zone:GetAttribute("Leaves") == plan.leaves and s.heard[#s.heard] == Train.LOUD)
		assert(#s.heard >= 6 and #s.heard <= 8, #s.heard)
	end,
	["a map that doesn't bring the train has no such way out"] = function()
		local s = start(0, true)
		assert(s.plan == nil)
		assert(#s.world.last(s.a, "RaidState")[1].exits == 0)
		to(s, s.world.now + 15 * 60)
		assert(#s.heard == 0 and solid(s) == nil and s.zone:GetAttribute("Comes") == nil)
	end,
	["its doors are open while people can get on, and shut while it moves"] = function()
		local plan = { stands = 100, leaves = 340 }
		local function is(t: number, shut: number, fold: number)
			local a, b = Train.shut(plan, t)
			assert(math.abs(a - shut) < 1e-6 and math.abs(b - fold) < 1e-6, `{t}: {a} {b}`)
		end
		is(90, 1, 1)
		is(100, 1, 1)
		is(103, 0, 0)
		is(337, 0, 0)
		is(340 + Train.PULLS + 0.2, 1, 1)
		is(400, 1, 1)
	end,
	["in a raid without one nobody is told, and the list doesn't say it either"] = function()
		local s = start(0.6)
		assert(s.plan == nil)
		for _, exit in s.world.last(s.a, "RaidState")[1].exits do
			assert(exit.id == "army_train" and exit.open, "the list gives it away")
		end
		to(s, s.world.now + 28 * 60)
		assert(solid(s) == nil and s.zone:GetAttribute("Comes") == nil)
		assert(HudLayout.asks(Extracts.get("army_train")) ~= "")
	end,
}
