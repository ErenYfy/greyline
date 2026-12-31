--!strict
local harness = require("./harness")
local Server = require("./server")
local CreateLayout = harness.shared("Menu/CreateLayout")
local Looks = harness.shared("Wear/Looks")
local Shapes = harness.shared("Wear/Shapes")
local Sheet = harness.shared("Menu/Sheet")

local LOOK = "hard,3,messy,4,full"

local function lobby(): (any, any)
	local world = Server.new()
	world.boot({}, "hideout")
	local player = world.join(1)
	world.pass(1)
	return world, player
end

return {
	["every look comes through the text unchanged, and anything else is refused"] = function()
		local seed = 0
		for _ = 1, 200 do
			local look = Looks.random(function(most: number)
				seed = (seed * 31 + 7) % 1009
				return seed % most + 1
			end)
			local back = Looks.read(Looks.write(look))
			for key, value in look do
				assert(back[key] == value, key)
			end
		end
		for _, wrong in
			{
				"",
				"hard",
				"hard,9,messy,4,full",
				"hard,1.5,messy,4,full",
				"x,1,messy,4,full",
				LOOK .. ",1",
				5,
				{},
			} :: { any }
		do
			assert(Looks.read(wrong) == nil, tostring(wrong))
		end
		assert(Looks.read(nil) == nil and Looks.read(string.rep("a", 500)) == nil)
	end,
	["every choice has its models"] = function()
		for _, face in Looks.faces do
			for _, hair in Looks.hairs do
				for _, beard in Looks.beards do
					local look = { face = face.id, skin = 1, hair = hair.id, tone = 1, beard = beard.id }
					for _, covered in { false, true } do
						for _, piece in Looks.pieces(look, covered, false) do
							local shape = Shapes.get(piece.id)
							assert(shape, piece.id)
							local found = piece.only == nil
							for _, mesh in shape.pieces do
								found = found or mesh.name == piece.only
							end
							assert(found, `{piece.id} has no {piece.only}`)
						end
					end
				end
			end
		end
	end,
	["no hair or beard pokes through a hat or a mask"] = function()
		local look = Looks.read("calm,1,bob,1,full")
		local function ids(covered: boolean, masked: boolean): string
			local list = {}
			for _, piece in Looks.pieces(look, covered, masked) do
				table.insert(list, piece.id .. (piece.only or ""))
			end
			return table.concat(list, " ")
		end
		assert(ids(false, false) == "head_calm hair_bobHead_Hair beard_full")
		assert(ids(true, true) == "head_calm hair_bobHead_Under")
		look = Looks.read("calm,1,mohawk,1,shadow")
		assert(ids(false, false) == "head_calm hair_shaved hair_mohawkHead_Hair beard_shadow")
		assert(ids(true, true) == "head_calm hair_shaved beard_shadow", "only what lies flat")
		for id, shape in Shapes.all do
			for _, piece in if shape.kind == "hair" then shape.pieces else {} do
				if piece.name == "Head_Under" then
					assert(piece.centre.Y + piece.size.Y / 2 < 0.3, `{id} is too high for a hat`)
				end
			end
		end
	end,
	["names are tidied, and strange ones refused"] = function()
		assert(Looks.name("  Old   Kessler ") == "Old Kessler")
		assert(Looks.name("Jürgen") == "Jürgen" and Looks.name("O'Neil-7") == "O'Neil-7")
		local long = string.rep("ü", Looks.LONGEST)
		assert(Looks.name(long) == long and Looks.name(long .. "a") == nil)
		for _, wrong in
			{
				"",
				"ab",
				"  a  ",
				"123",
				"a\0bc",
				"<b>x</b>",
				"\u{202E}abc",
				"abc\u{200B}",
				"\xff\xff\xff",
				7,
				{},
			} :: { any }
		do
			local name, why = Looks.name(wrong)
			assert(name == nil and why, tostring(wrong))
		end
	end,
	["the screen fits, and every button does something"] = function()
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 3440, 1440 } } do
			local screen: any = { width = size[1], height = size[2], look = Looks.DEFAULT, name = "Kessler" }
			local actions = 0
			for i, e in CreateLayout.solve(screen) do
				assert(
					e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] + 1 and e.y + e.h <= size[2] + 1,
					e.text
				)
				if e.action then
					actions += 1
					local _, at = Sheet.at(CreateLayout.solve(screen), e.x + e.w / 2, e.y + e.h / 2)
					assert(at == i, `something lies over {e.text}`)
				end
			end
			assert(actions == 6 + #Looks.skins - 1 + #Looks.tones - 1 + 2, `{actions}`)
			screen.name = "x"
			for _, e in CreateLayout.solve(screen) do
				assert(e.action == nil or e.action.name ~= "make", "a name that can't be used")
			end
		end
	end,
	["a new player makes one soldier, and keeps it"] = function()
		local world, player = lobby()
		assert(world.last(player, "Soldier")[1] == false, "not asked for one")
		world.ask(player, "Soldier", "Kessler", "nonsense")
		world.pass(2)
		world.ask(player, "Soldier", "x", LOOK)
		world.pass(2)
		world.ask(player, "Soldier", "bad man", LOOK)
		world.pass(2)
		world.noFilter = true
		world.ask(player, "Soldier", "Kessler", LOOK)
		world.noFilter = nil
		world.pass(2)
		assert(world.saved.player_1.soldier == nil and world.last(player, "Soldier")[2], "saved anyway")
		world.ask(player, "Soldier", " Kessler ", LOOK)
		world.pass(2)
		local soldier = world.saved.player_1.soldier
		assert(soldier.name == "Kessler" and soldier.look == LOOK)
		assert(world.last(player, "Soldier")[1] == true and player:GetAttribute("SoldierName") == "Kessler")
		world.ask(player, "Soldier", "Somebody", "calm,1,bob,1,none")
		world.pass(2)
		assert(world.saved.player_1.soldier.name == "Kessler", "made twice")
	end,
	["the mannequin in the lobby gets the look"] = function()
		local world, player = lobby()
		world.ask(player, "Soldier", "Kessler", LOOK)
		world.pass(1)
		assert(world.lastBody:GetAttribute("Soldier") == LOOK)
	end,
}
