--!strict
local Server = require("./server")
local harness = require("./harness")
local Check = harness.shared("Wear/Check")
local Fit = harness.shared("Wear/Fit")
local Items = harness.shared("Items")
local Rules = harness.shared("Wear/Rules")
local Shapes = harness.shared("Wear/Shapes")
local Soldier = harness.shared("Wear/Soldier")
local Surface = harness.shared("Wear/Surface")
local Worn = harness.shared("Wear/Worn")
local near = harness.near

local function ofKind(kind: string): { string }
	local ids = {}
	for id, shape in Shapes.all do
		if shape.kind == kind then
			table.insert(ids, id)
		end
	end
	return ids
end

local function find(placed: { any }, item: string, name: string): any
	for _, piece in placed do
		if piece.item == item and piece.name == name then
			return piece
		end
	end
	error(`{item} has no {name}`)
end

-- How far the item's front, back and top were moved out.
local function moved(worn: { string }, id: string): (number, number, number)
	local front, back, up = 0, 0, 0
	for _, piece in Fit.solve(worn) do
		if piece.item == id and piece.body == "UpperTorso" then
			for _, own in Shapes.get(id).pieces do
				if own.name == piece.name then
					front =
						math.max(front, own.centre.Z - own.size.Z / 2 - (piece.offset.Z - piece.size.Z / 2))
					back = math.max(back, piece.offset.Z + piece.size.Z / 2 - own.centre.Z - own.size.Z / 2)
					up = piece.offset.Y - own.centre.Y
				end
			end
		end
	end
	return front, back, up
end

return {
	["on a bare body every item sits exactly where its model was made"] = function()
		for id, shape in Shapes.all do
			if shape.fits then
				continue
			end
			local placed = Fit.solve({ id })
			assert(#placed == #shape.pieces, id)
			for i, piece in shape.pieces do
				assert(Soldier.SIZES[piece.body], `{id}: no body part {piece.body}`)
				near((placed[i].offset.Position - piece.centre).Magnitude, 0, 1e-4, id)
				near((placed[i].size - piece.size).Magnitude, 0, 1e-4, id)
			end
		end
	end,
	["an armband goes around arm guards"] = function()
		for _, armor in { "vest_heavy", "armor_citadel" } do
			local placed = Fit.solve({ "armband_red", armor })
			local band = find(placed, "armband_red", "LeftUpperArm_Band")
			local guard = find(placed, armor, "LeftUpperArm_Fabric")
			for _, axis in { "X", "Z" } do
				local apart = math.abs(band.offset.Position[axis] - guard.offset.Position[axis])
				assert(band.size[axis] / 2 > guard.size[axis] / 2 + apart, `{armor} {axis}`)
			end
		end
	end,
	["every rig lies on every armor"] = function()
		for _, armor in ofKind("armor") do
			for _, rig in ofKind("rig") do
				local front, back, up = moved({ rig, armor }, rig)
				local what = `{rig} on {armor}`
				assert(front >= 0 and front < 0.4 and back >= 0 and back < 0.4, `{what}: {front} {back}`)
				assert(up >= 0 and up < 0.4, `{what}: up {up}`)
				-- Moved that far, most of it is outside the armor.
				local worn, inside =
					Surface.read(Shapes.get(armor).surface.frontOut),
					Surface.read(Shapes.get(rig).surface.frontIn)
				near(Surface.push("front", worn, inside, up), front, 0.011, what)
			end
		end
	end,
	["every pack lies on every rig and carrier, over armor too"] = function()
		for _, pack in ofKind("pack") do
			for _, rig in ofKind("rig") do
				local front, back = moved({ "uniform_combat_multi", "armor_rampart", rig, pack }, pack)
				assert(front < 0.7 and back < 0.9, `{pack} on {rig}: {front} {back}`)
			end
			for _, carrier in ofKind("carrier") do
				local front, back = moved({ carrier, pack }, pack)
				assert(front < 0.4 and back < 0.4, `{pack} on {carrier}: {front} {back}`)
			end
		end
	end,
	["front and back pieces move without being stretched"] = function()
		local placed = Fit.solve({ "armor_gatekeeper", "rig_split6" })
		for _, piece in Shapes.get("rig_split6").pieces do
			local size = find(placed, "rig_split6", piece.name).size
			if string.find(piece.name, "_Middle") then
				assert(size.Z >= piece.size.Z, piece.name)
			else
				near(size.Z, piece.size.Z, 1e-3, piece.name)
			end
		end
	end,
	["the order things were put on doesn't matter"] = function()
		local a = Fit.solve({ "pack_ruck", "uniform_combat_tan", "rig_split6", "armor_pi4" })
		local b = Fit.solve({ "armor_pi4", "rig_split6", "pack_ruck", "uniform_combat_tan" })
		assert(#a == #b)
		for i, piece in a do
			assert(piece.item == b[i].item and piece.offset == b[i].offset, piece.name)
		end
	end,
	["night vision comes down in front of the eyes and goes up out of the way"] = function()
		for id, shape in Shapes.all do
			if shape.mount == nil then
				continue
			end
			for helmet in shape.fits do
				local worn = { helmet, "hp_strake_g24", id }
				local down = find(Fit.solve(worn, { nightVisionDown = true }), id, "Head_Body").offset
				local up = find(Fit.solve(worn), id, "Head_Body").offset
				assert(down.Z < -0.7 and math.abs(down.Y) < 0.3, `{id} on {helmet}: {down.Position}`)
				assert(up.Y > down.Y + 0.4, `{id} on {helmet}: {up.Position}`)
			end
		end
	end,
	["visors close over the face"] = function()
		for id, shape in Shapes.all do
			if shape.face and shape.hinge then
				local helmet = if shape.fits then next(shape.fits) else nil
				local worn = if helmet then { helmet, id } else { id }
				local piece = shape.hinge.moving[1]
				local down = find(Fit.solve(worn, { visorDown = true }), id, piece).offset
				local up = find(Fit.solve(worn), id, piece).offset
				assert(down.Y < up.Y - 0.2 and down.Z < -0.2, `{id}: {down.Position}`)
			end
		end
	end,
	["helmet parts only show on a helmet that takes them"] = function()
		assert(#Fit.solve({ "hp_strake_g24" }) == 0)
		assert(#Fit.solve({ "hp_strake_g24", "helmet_ashby_cs" }) == #Shapes.get("helmet_ashby_cs").pieces)
		assert(Shapes.seat("helmet_kordava_k47_px", "hp_strake_g24"), "colours take the same parts")
	end,
	["what can't be worn together"] = function()
		assert(Rules.clash({ "helmet_kordava_k47" }, "headset_quillmere_c3") == "helmet_kordava_k47")
		assert(Rules.clash({ "headset_quillmere_c3" }, "helmet_pasgt") == "headset_quillmere_c3")
		assert(Rules.clash({ "helmet_varrow_hc" }, "headset_quillmere_c3") == nil)
		assert(
			Rules.clash({ "helmet_varrow_hc", "hp_ear_covers" }, "headset_strake_g1_mic") == "hp_ear_covers"
		)
		assert(Rules.clash({ "helmet_kordava_lynx", "hp_lynx_visor" }, "face_strake_m50") == "hp_lynx_visor")
		assert(Rules.clash({ "helmet_kordava_lynx", "hp_lynx_visor" }, "face_hollowmere_ski") == nil)
		assert(Rules.clash({ "eyes_ostrin_roamer" }, "face_grimwald_gp5") == "eyes_ostrin_roamer")
		assert(Rules.clash({ "hp_strake_g24" }, "hp_faceshield_clear") == "hp_strake_g24")
		assert(Rules.clash({ "face_strake_mesh" }, "hp_mandible") == "face_strake_mesh")
	end,
	["every worn item has a model, and every model an item"] = function()
		local slots = { "helmet", "headset", "eyes", "face", "armor", "rig", "backpack", "armband" }
		for _, def in Items.list do
			if def.fits or table.find(slots, def.slots[1]) then
				assert(Shapes.get(def.id), `{def.id} has no model`)
			end
		end
		for id, shape in Shapes.all do
			assert(shape.kind == "uniform" or Items.get(id), `{id} has no item`)
		end
	end,
	["every helmet part goes on a helmet that has its slot"] = function()
		for id, shape in Shapes.all do
			if shape.fits then
				local def = Items.get(id)
				assert(#def.fits > 0, id)
				for _, host in def.fits do
					assert(table.find(Items.get(host).partSlots, def.slots[1]), `{id} on {host}`)
				end
			end
		end
	end,
	["carriers have armor and pouches, plain rigs have no armor"] = function()
		for _, id in ofKind("carrier") do
			local def = Items.get(id)
			assert(def.armor and #def.grids > 0 and def.slots[1] == "rig", id)
		end
		for _, id in ofKind("rig") do
			assert(Items.get(id).armor == nil and #Items.get(id).grids > 0, id)
		end
	end,
	["a bad import is noticed"] = function()
		local model = {}
		for _, piece in Shapes.get("helmet_varrow_hc").pieces do
			model[piece.name] = { size = piece.size, textured = true }
		end
		assert(#Check.problems("helmet_varrow_hc", model) == 0)
		model.Head_Shell.size *= 100
		model.Head_Trim.textured = false
		model.Head_Rails = nil
		assert(#Check.problems("helmet_varrow_hc", model) == 3)
		assert(#Check.body(Soldier.SIZES) == 0)
	end,
	["the character shows what the person wears, and the body what is left on it"] = function()
		local world = Server.new()
		local Wear = world.load("Wear")
		Wear.start()
		local character = require("./instances").character(world.workspace)
		local person: any = {
			uid = "p",
			id = "@person",
			parts = {
				helmet = {
					uid = "h",
					id = "helmet_varrow_hc",
					parts = { mount = { uid = "m", id = "hp_strake_g24" } },
				},
				primary = { uid = "g", id = "ar556_sentry" },
			},
		}
		Wear.follow(character, person)
		assert(character:HasTag("Soldier"))
		assert(character:GetAttribute("Worn") == "helmet_varrow_hc,hp_strake_g24," .. Wear.UNIFORM)
		person.parts.rig = { uid = "r", id = "rig_split6" }
		world.pass(0.5)
		assert(table.find(Worn.read(character:GetAttribute("Worn")), "rig_split6"))
		Wear.follow(character, { uid = "b", id = "@person", parts = {} } :: any)
		assert(character:GetAttribute("Worn") == Wear.UNIFORM)
	end,
}
