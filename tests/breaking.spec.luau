--!strict
-- Things in the world that react: glass, lamps, thin walls and loose things.
local harness = require("./harness")
local Cells = harness.shared("Core/Cells")
local Fragile = harness.shared("Map/Fragile")
local Lamps = harness.shared("Map/Lamps")
local Glow = harness.shared("Ai/Glow")
local Items = harness.shared("Items")
local Loose = harness.shared("Map/Loose")
local Map = harness.shared("Map")
local Pierce = harness.shared("Guns/Pierce")
local Projectile = harness.shared("Guns/Projectile")
local Props = harness.shared("Map/Props")
local Tumble = harness.shared("Map/Tumble")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 0.01
end

return {
	["thin wood and sheet metal let a rifle through, stone and thick steel don't"] = function()
		local rifle = 40
		for material, thick in { WoodPlanks = 0.4, Plaster = 0.4, Metal = 0.3, Cardboard = 1, Glass = 0.05 } do
			local left = Pierce.left(material, thick, rifle, 1)
			assert(left and left < 1 and left > 0.5, `{material}: {left}`)
		end
		for material, thick in { Brick = 0.6, Concrete = 0.4, CeramicTiles = 0.4, Ground = 0.1, Metal = 1 } do
			assert(Pierce.left(material, thick, rifle, 1) == nil, material)
		end
		assert(Pierce.left("WoodPlanks", 1.9, rifle, 1) == nil, "a whole tree")
	end,
	["more wall, a weaker round and a slower one all leave less"] = function()
		local function left(thick: number, penetration: number, speed: number): number
			return Pierce.left("WoodPlanks", thick, penetration, speed) or 0
		end
		assert(left(0.3, 40, 1) > left(0.6, 40, 1))
		assert(left(0.4, 60, 1) > left(0.4, 25, 1))
		assert(left(0.4, 40, 1) > left(0.4, 40, 0.6))
		-- One wall after the other stops any round in the end.
		for _, def in Items.list do
			if def.ammo then
				local speed, walls = 1, 0
				while speed > 0 and walls < 50 do
					speed *= Pierce.left("Plaster", 0.4, def.ammo.penetration, speed) or 0
					walls += 1
				end
				assert(walls < 50, def.id)
			end
		end
	end,
	["a bullet goes on from where it came out"] = function()
		local bullet = Projectile.new(Vector3.zero, Vector3.xAxis, 3000, 0.5)
		Projectile.step(bullet, 1 / 60)
		local before = bullet.velocity.Magnitude
		Projectile.leave(bullet, Vector3.new(20, 0, 0), 0.5)
		assert(near(bullet.velocity.Magnitude, before / 2) and bullet.position.X == 20)
		assert(math.abs(bullet.travelled - 20) < 0.5)
	end,
	["a pane is only broken by what goes through it"] = function()
		local pane = { at = CFrame.new(10, 4, 0) * CFrame.Angles(0, math.pi / 2, 0), wide = 6, high = 5 }
		local share = Fragile.crossing(pane, Vector3.new(0, 6, 0), Vector3.new(20, 6, 0))
		assert(share and near(share, 0.5))
		assert(Fragile.crossing(pane, Vector3.new(20, 6, 2), Vector3.new(0, 6, 2)))
		for _, line in
			{
				{ Vector3.new(0, 6, 0), Vector3.new(9, 6, 0) }, -- stops before it
				{ Vector3.new(0, 6, 4), Vector3.new(20, 6, 4) }, -- beside
				{ Vector3.new(0, 3, 0), Vector3.new(20, 3, 0) }, -- below
				{ Vector3.new(0, 9.5, 0), Vector3.new(20, 9.5, 0) }, -- above
				{ Vector3.new(9, 6, -5), Vector3.new(9, 6, 5) }, -- along
			}
		do
			assert(Fragile.crossing(pane, line[1], line[2]) == nil)
		end
	end,
	["a sheet of glass is a pane whichever way it stands"] = function()
		local along = Fragile.sheet(Vector3.new(5, 6, 0.1), CFrame.new(0, 5, 0))
		local across = Fragile.sheet(Vector3.new(0.1, 6, 5), CFrame.new(0, 5, 0))
		assert(Fragile.crossing(along, Vector3.new(1, 3, 4), Vector3.new(1, 3, -4)))
		assert(along.wide == 5 and along.high == 6 and across.wide == 5)
		assert(Fragile.crossing(across, Vector3.new(4, 7, 2), Vector3.new(-4, 7, 2)))
		assert(Fragile.crossing(along, Vector3.new(1, 1.5, 4), Vector3.new(1, 1.5, -4)) == nil, "below it")
	end,
	["every window has a broken twin of the same size"] = function()
		local count = 0
		for id, prop in Props do
			local wide, high = Fragile.window(id)
			if wide and high then
				count += 1
				local twin = Props[Fragile.broken(id)]
				assert(twin, `{id} has no broken twin`)
				assert(near(twin.high[2], prop.high[2]) and twin.collide == "window", id)
				assert(Fragile.window(Fragile.broken(id)) == nil, "a broken one breaks again")
			end
		end
		assert(count > 15)
	end,
	["nearly every light of the map has a lamp that can be shot"] = function()
		local lights, housed = 0, 0
		for _, area in Map.areas do
			local sketch = area.build()
			local models = {}
			for _, piece in sketch.pieces do
				if piece.kind == "prop" and Fragile.LAMPS[piece.id] then
					local at = CFrame.new(piece.at[1], piece.at[2], piece.at[3])
						* CFrame.Angles(0, math.rad(piece.turn[2]), 0)
					table.insert(models, { id = piece.id, at = at })
				end
			end
			local all = Lamps.of(sketch)
			table.move(sketch.lights, 1, #sketch.lights, #all + 1, all)
			for _, light in all do
				lights += 1
				local bulb = light.bulb or light.at
				for _, model in models do
					local at = Vector3.new(bulb[1], bulb[2], bulb[3])
					if Fragile.housed(model.id, model.at, at) then
						housed += 1
						break
					end
				end
			end
		end
		assert(housed / lights > 0.94, `{housed} of {lights}`)
	end,
	["a lamp that is out leaves people in the dark"] = function()
		assert(Glow.sky(1, true) < Glow.sky(1, false) and Glow.sky(0, false) == 0)
		local under = Glow.lamp(Vector3.new(0, -6, 0), 30, 1.2, nil)
		local far = Glow.lamp(Vector3.new(20, -6, 0), 30, 1.2, nil)
		assert(under > far and far > 0 and under < 1)
		assert(Glow.lamp(Vector3.new(31, 0, 0), 30, 1.2, nil) == 0)
		-- One with a shade lights only what is below it.
		assert(Glow.lamp(Vector3.new(0, -6, 0), 30, 1.2, 140) == under)
		assert(Glow.lamp(Vector3.new(0, 6, 0), 30, 1.2, 140) == 0)
	end,
	["loose things fly further the lighter they are, and never like a bullet"] = function()
		for id, kind in Loose do
			assert(Props[id], id)
			assert(kind.kilos > 0 and not (kind.kicked and kind.kilos > 5), id)
			for _, speed in
				{
					Tumble.shot(kind, 46, 3000),
					Tumble.blast(kind, 0),
					Tumble.blow(kind),
					Tumble.shot(kind, 4, 3000),
				}
			do
				assert(speed > 0 and speed <= 34, `{id}: {speed}`)
			end
			assert(Tumble.blast(kind, Tumble.BLAST_REACH + 1) == 0)
			assert(Tumble.kick(kind, Vector3.new(2, 0, 0)) == nil, "tiptoeing knocks things over")
		end
		assert(Tumble.shot(Loose.tin_can, 4, 2500) > Tumble.shot(Loose.office_chair, 4, 2500))
		assert(Tumble.kick(Loose.beer_bottle, Vector3.new(16, 0, 0)).X > 8)
		assert(Tumble.kick(Loose.office_chair, Vector3.new(16, 0, 0)) == nil)
	end,
	["loose things clatter when they land, not while they fall"] = function()
		local frame = 1 / 60
		local falling = Vector3.new(3, -20, 0)
		assert(Tumble.knock(falling, falling - Vector3.new(0, 196.2 * frame, 0), frame) == nil)
		assert(Tumble.knock(falling, falling - Vector3.new(0, 196.2 / 20, 0), 1 / 20) == nil)
		local hard = Tumble.knock(falling, Vector3.new(3, 6, 0), frame)
		local soft = Tumble.knock(Vector3.new(3, -5, 0), Vector3.new(3, 1, 0), frame)
		assert(hard and soft and hard > soft and hard <= 1)
		assert(Tumble.roll(Vector3.new(6, 0, 0)) > Tumble.roll(Vector3.new(2, 0, 0)))
		assert(Tumble.roll(Vector3.new(6, -10, 0)) == 0 and Tumble.roll(Vector3.zero) == 0)
	end,
	["loose things lie about the map, always the same ones"] = function()
		local count = 0
		for _, area in Map.areas do
			local first, second = {}, {}
			for _, list in { first, second } do
				for _, piece in area.build().pieces do
					if Loose[piece.id] then
						table.insert(list, `{piece.id} {piece.at[1]} {piece.at[2]} {piece.at[3]}`)
					end
				end
			end
			count += #first
			assert(table.concat(first, ";") == table.concat(second, ";"), area.zone)
		end
		assert(count > 200, `{count}`)
	end,
	["what is near a line is found"] = function()
		local cells = Cells.new(32)
		for x = -200, 200, 10 do
			cells:put(x, Vector3.new(x, 0, x))
		end
		local found = cells:along(Vector3.new(-5, 0, -5), Vector3.new(45, 0, 45), 2)
		for x = 0, 40, 10 do
			assert(table.find(found, x), `{x}`)
		end
		assert(not table.find(found, 200))
		cells:put(200, Vector3.zero) -- it moved
		assert(table.find(cells:near(Vector3.zero, 1), 200))
		cells:remove(200)
		assert(not table.find(cells:near(Vector3.zero, 1), 200))
		assert(not table.find(cells:near(Vector3.new(200, 0, 200), 1), 200))
	end,
}
