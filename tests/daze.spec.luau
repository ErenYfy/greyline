--!strict
-- A blast and a flash have to be felt and must not hurt anybody's real eyes.
local harness = require("./harness")
local Cloud = harness.shared("Grenades/Cloud")
local Daze = harness.shared("Effects/Daze")
local Flash = harness.shared("Grenades/Flash")
local Grenades = harness.shared("Grenades")
local Settings = harness.shared("Settings")
local Vector3 = harness.Vector3

local FRONT = Vector3.new(0, 0, 1)

return {
	["a blast is a shove close by and a rumble far off"] = function()
		local function turned(distance: number, covered: number): number
			local daze, most = Daze.new(), 0
			Daze.blast(daze, distance, FRONT * distance, covered)
			for _ = 1, 120 do
				most = math.max(most, math.deg(Daze.step(daze, 1 / 60).turn.Magnitude))
			end
			return most
		end
		local near, room, far = turned(8, 0), turned(40, 0), turned(200, 0)
		assert(near > 4 and near < 14, `{near} degrees right beside it`)
		assert(room > 0.4 and room < near / 2 and far > 0.02 and far < room, `{room} {far}`)
		assert(turned(8, 1) < near * 0.6, "a wall is no help")
		local half = turned(8, 0.5)
		assert(half < near and half > turned(8, 1), "half a wall helps half")
		assert(turned(500, 0) < 0.001)
	end,

	["it shoves away from where it was"] = function()
		local daze = Daze.new()
		Daze.blast(daze, 10, Vector3.new(10, 0, 0), 0) -- it went off on the left
		for _ = 1, 6 do
			Daze.step(daze, 1 / 60)
		end
		assert(daze.push.Y < 0 and daze.push.Z < 0, "not to the right")
	end,

	["everything is calm again after a while"] = function()
		for _, rate in { 20, 60, 144 } do
			local daze = Daze.new()
			Daze.blast(daze, 2, FRONT, 0)
			Daze.flash(daze, Flash.BLIND, Flash.BLIND)
			local look
			for _ = 1, 25 * rate do
				look = Daze.step(daze, 1 / rate)
			end
			assert(look.turn.Magnitude < 0.001 and look.white == 0 and look.spot == 0)
			assert(look.blur < 0.1 and look.grey < 0.01 and look.dark < 0.01)
		end
	end,

	-- The usual rule for screens: no more than three flashes in any second. Here it
	-- is one, however many go off.
	["however many are thrown, the picture never flickers"] = function()
		for run = 1, 60 do
			local daze, bright = Daze.new(), {}
			for frame = 1, 600 do
				if frame % (4 + run) == 1 then
					Daze.flash(daze, 0.5 + (frame * 7 + run * 13) % 50 / 10, Flash.BLIND)
				end
				table.insert(bright, Daze.step(daze, 1 / 60).white)
			end
			-- Every rise by a tenth after a fall by a tenth is one flash.
			local rises, low, up = {}, 0, false
			local high = 0
			for frame, now in bright do
				if up then
					high = math.max(high, now)
					if now < high - 0.1 then
						up, low = false, now
					end
				else
					low = math.min(low, now)
					if now > low + 0.1 then
						up, high = true, now
						table.insert(rises, frame)
					end
				end
			end
			for i = 3, #rises do
				assert(rises[i] - rises[i - 2] > 60, `flickers with one every {4 + run} frames`)
			end
		end
	end,

	["a flash takes the sight as long as the rules say"] = function()
		local daze, blind = Daze.new(), 0
		Daze.flash(daze, Flash.BLIND, Flash.BLIND)
		for _ = 1, 600 do
			blind += if Daze.step(daze, 1 / 60).white > 0.5 then 1 / 60 else 0
		end
		assert(blind > Flash.BLIND * 0.5 and blind < Flash.BLIND, `{blind} s`)
		assert(Settings.clean({}).softFlash == false and Settings.clean({ softFlash = true }).softFlash)
	end,

	["inside smoke one sees nothing, outside it's clear"] = function()
		local radius, spot = Grenades.get("grenade_smoke").smoke.radius, Vector3.new(0, 0, 0)
		assert(Cloud.inside(spot, radius, Cloud.middle(spot, radius)) == 1)
		assert(Cloud.inside(spot, radius, Vector3.new(radius * 1.1, 5, 0)) == 0)
		assert(Cloud.inside(spot, 0, spot) == 0)
		local edge = Cloud.inside(spot, radius, Cloud.middle(spot, radius) + Vector3.new(radius * 0.8, 0, 0))
		assert(edge > 0.3 and edge < 0.9, `{edge}`)
	end,

	["each smoke is plainly of its colour"] = function()
		for id, strongest in { [""] = "G", _red = "R", _violet = "B" } :: { [string]: string } do
			local colour = Grenades.get(`grenade_smoke{id}`).smoke.colour
			local most = math.max(colour.R, colour.G, colour.B)
			assert((colour :: any)[strongest] == most, `smoke{id}`)
			assert(1 - math.min(colour.R, colour.G, colour.B) / most > 0.3, `smoke{id} is grey`)
		end
	end,
}
