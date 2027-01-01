--!strict
-- The war beyond the town, and the crows that fly up where somebody walks.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Afar = harness.shared("Afar")
local Alive = harness.shared("Map/Alive")
local Crows = harness.shared("Crows")
local Here = harness.shared("Map/Here")
local Marks = harness.shared("Map/Marks")
local Movement = harness.shared("Movement")
local Vector3 = harness.Vector3

local TOWN = "station_street,miners_flats,station"

local function town(read: any)
	Here.set(function(name)
		return if name == "Places" then read else nil
	end)
end

return {
	["something far away happens every few minutes, and never twice at once"] = function()
		local day, night, shells = 0, 0, 0
		for slot = 1, 3000 do
			local what = Afar.happening(slot, true)
			day += if Afar.happening(slot, false) then 1 else 0
			if what then
				night += 1
				shells += if what.kind == "shelling" then 1 else 0
				assert(what.at + Afar.LASTS[what.kind] <= Afar.SLOT, what.kind)
			end
		end
		-- One in about three minutes by day, and shells in five.
		assert(day / 3000 > 0.48 and day / 3000 < 0.6, `{day}`)
		assert(night > day and night / 3000 < 0.8 and shells / 3000 < 0.4)
	end,
	["shells glow softly, one after the other, and are heard seconds later"] = function()
		local found = 0
		for slot = 1, 400 do
			local what = Afar.happening(slot, false)
			if what == nil or what.kind ~= "shelling" then
				continue
			end
			found += 1
			for i, round in what.rounds do
				assert(round.far > 4 and round.at + round.far + 5 < Afar.LASTS.shelling)
				local before = what.rounds[i - 1]
				assert(before == nil or round.at - before.at >= 3)
				-- Over the hills in the west and north-west.
				assert(round.turn % 360 > 240 and round.turn % 360 < 340, `{round.turn}`)
			end
		end
		assert(found > 50)
		local last, tops = 0, 0
		for since = 0, 2.5, 0.02 do
			local now = Afar.glow(since)
			assert(math.abs(now - last) < 0.12, "a flash")
			tops += if now > 0.995 then 1 else 0
			last = now
		end
		assert(tops > 0 and last == 0)
	end,
	["a flare goes up, burns evenly and goes out once"] = function()
		local lit, out = false, false
		for since = 0, Afar.LASTS.flare, 0.1 do
			local high, bright = Afar.flare(since)
			assert(high > 0 and high <= 1)
			assert(not (out and bright > 0), "it lights up again")
			out = out or (lit and bright == 0)
			lit = lit or bright == 1
		end
		assert(lit and out)
	end,
	["loose metal moves more in more wind, and every sheet does"] = function()
		local function count(wind: number): (number, { [number]: boolean })
			local moved, places = 0, {}
			for slot = 1, 2000 do
				local which = Afar.gust(slot, wind, 3)
				if which then
					moved += 1
					places[which] = true
				end
			end
			return moved, places
		end
		local little, much = count(0.2), count(1)
		local _, places = count(0.5)
		assert(count(0) == 0 and little > 0 and much > little * 2 and much < 1400)
		assert(places[1] and places[2] and places[3] and Afar.gust(1, 1, 0) == nil)
	end,
	["whoever creeps gets closer to crows than whoever runs"] = function()
		local creep, walk, run =
			Crows.reach(Movement.CROUCH), Crows.reach(Movement.WALK), Crows.reach(Movement.SPRINT)
		assert(creep < 10 and walk > creep + 4 and run > walk + 6 and Crows.reach(0) == 0)
		local middle = Vector3.zero
		local function near(speed: number, player: boolean): boolean
			local mover = { at = Vector3.new(12, 0, 0), speed = speed, player = player }
			return Crows.startled(middle, { mover }) == mover
		end
		for _, player in { true, false } do -- players and enemies alike
			assert(near(Movement.WALK, player) and not near(Movement.CROUCH, player) and not near(0, player))
		end
		assert(Crows.about(false, 0) and not Crows.about(true, 0) and not Crows.about(false, 0.9))
	end,
	["they fly up and away without a jump, and land where they sat"] = function()
		local way = Vector3.new(0.6, 0, 0.8)
		for roll = 0, 1, 0.25 do
			local last: any = nil
			for since = 0, Crows.GONE, 1 / 60 do
				local at = Crows.flight(way, roll, since)
				if at then
					assert((at - (last or Vector3.zero)).Magnitude < 1, `a jump after {since} s`)
					assert(last == nil or at.Y >= last.Y)
				end
				last = at
			end
			assert(last:Dot(way) > 150 and last.Y > 25)
			assert(Crows.flight(way, roll, Crows.landing(Crows.COMES)) == nil)
			last = nil
			for since = 0, Crows.COMES, 1 / 60 do
				local at = Crows.flight(way, roll, Crows.landing(since)) or Vector3.zero
				assert(last == nil or (at - last).Magnitude < 1.5)
				last = at
			end
		end
	end,
	["crows sit away from starts and ways out"] = function()
		town(TOWN)
		local flocks = Alive.flocks()
		assert(#flocks >= 10 and #Alive.sheets() == 3)
		for _, flock in flocks do
			assert(#flock >= 2 and #flock <= 5)
			local middle = Vector3.zero
			for _, at in flock do
				middle += at.Position / #flock
			end
			-- Even somebody who runs the moment they start doesn't send them up.
			for _, mark in Marks.now() do
				local off = (mark.at - middle).Magnitude
				if mark.tag == "PlayerSpawn" then
					assert(off > Crows.reach(Movement.SPRINT), `{mark.attributes.Group}: {off}`)
				end
			end
		end
		town(nil)
		assert(#Alive.flocks() == 0 and #Alive.sheets() == 0)
	end,
	["on the server they go up for everybody once, and come back when it's quiet"] = function()
		local world = Server.new()
		world.workspace:SetAttribute("Places", TOWN)
		world.workspace:SetAttribute("Mist", true)
		world.workspace:SetAttribute("SkyHour", 12)
		world.workspace:SetAttribute("SkyKind", "cloudy")
		world.models = { Crow = instances.new("Model") }
		world.boot({ Range = { build = function() end, hit = function() end } })
		town(TOWN)
		local middle = Alive.flocks()[1][1].Position
		town(nil)
		local player = world.join(1, middle + Vector3.new(30, 0, 0))
		world.pass(2)
		local state = world.workspace:FindFirstChild("Crows")
		assert(state and state:GetAttribute("Gone1") == 0)
		local root = player.Character:FindFirstChild("HumanoidRootPart")
		for step = 1, 10 do
			root.Position = middle + Vector3.new(30 - step * 2.5, 0, 0)
			world.pass(0.25)
		end
		local gone = state:GetAttribute("Gone1")
		assert(gone > 0 and state:GetAttribute("Gone5") == 0)
		assert(state:GetAttribute("Way1").X < 0, "towards whoever came")
		world.pass(320)
		assert(state:GetAttribute("Gone1") == gone, "back while somebody stands there")
		root.Position = middle + Vector3.new(0, 0, 300)
		world.pass(10)
		assert(state:GetAttribute("Gone1") == 0)
		-- They go by themselves when it gets dark, and that isn't a sign of anybody.
		world.workspace:SetAttribute("SkyHour", 1)
		world.pass(5)
		assert(state:GetAttribute("Gone1") < 0)
	end,
}
