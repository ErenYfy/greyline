--!strict
local Server = require("./server")
local harness = require("./harness")
local Check = harness.shared("Wear/Check")
local Cloth = harness.shared("Wear/Cloth")
local Fit = harness.shared("Wear/Fit")
local Items = harness.shared("Items")
local Light = harness.shared("Wear/Light")
local Rules = harness.shared("Wear/Rules")
local Shapes = harness.shared("Wear/Shapes")
local Soldier = harness.shared("Wear/Soldier")
local Surface = harness.shared("Wear/Surface")
local UniformLayout = harness.shared("Wear/UniformLayout")
local Uniforms = harness.shared("Wear/Uniforms")
local Vision = harness.shared("Wear/Vision")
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
	["cloth is told from what shines"] = function()
		assert(Cloth.is("uniform_miner_br", "LeftUpperLeg") and Cloth.is("daypack", "UpperTorso_Fabric_Back"))
		assert(
			not Cloth.is("helmet_miner", "Head_Shell") and not Cloth.is("armor_pi4", "UpperTorso_Hardware")
		)
		assert(not Cloth.is("uniform_cordon_coat", "UpperTorso"), "that one is rubber")
	end,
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
	["a cap goes around a mask that covers the whole head"] = function()
		local function width(worn: { string }): number
			for _, placed in Fit.solve(worn) do
				if placed.item == "hat_bandana" then
					return placed.size.X
				end
			end
			error("no hat")
		end
		local bare = width({ "hat_bandana" })
		assert(width({ "hat_bandana", "face_grimwald_gp5" }) > bare * 1.03)
		assert(width({ "hat_bandana", "face_hollowmere_neoprene" }) == bare)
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
	["a scarf gives way to a closed helmet, and a hat to big goggles"] = function()
		local alone = find(Fit.solve({ "face_hollowmere_shemagh" }), "face_hollowmere_shemagh", "Head_Cloth")
		local under = find(
			Fit.solve({ "helmet_picket", "face_hollowmere_shemagh" }),
			"face_hollowmere_shemagh",
			"Head_Cloth"
		)
		assert(under.size.X < alone.size.X and under.offset.LookVector.Y > 0.1) -- in, and the front stays up
		local low = find(Fit.solve({ "hat_boonie" }), "hat_boonie", "Head_Hat")
		local high = find(Fit.solve({ "hat_boonie", "eyes_lumivane_otw" }), "hat_boonie", "Head_Hat")
		assert(high.offset.Position.Y > low.offset.Position.Y)
	end,
	["night vision stands in front of goggles and gas masks, and its arm reaches"] = function()
		local base = { "helmet_varrow_hc", "hp_strake_g24", "hp_nvg_b7" }
		local function at(extra: string?, item: string, name: string): any
			local worn = table.clone(base)
			if extra then
				table.insert(worn, extra)
			end
			return find(Fit.solve(worn, { nightVisionDown = true }), item, name)
		end
		local bare = at(nil, "hp_nvg_b7", "Head_Eyecup").offset.Position.Z
		local goggles = at("eyes_lumivane_gk50", "hp_nvg_b7", "Head_Eyecup").offset.Position.Z
		local mask = at("face_grimwald_gp5", "hp_nvg_b7", "Head_Eyecup").offset.Position.Z
		assert(goggles < bare - 0.03 and mask < goggles - 0.05)
		local arm, longer =
			at(nil, "hp_strake_g24", "Head_Arm"), at("face_grimwald_gp5", "hp_strake_g24", "Head_Arm")
		assert(longer.size.Y > arm.size.Y * 1.1)
	end,
	["a bag slides down the back of someone who lies down, its straps stay"] = function()
		local up, down = Fit.solve({ "pack_ruck" }), Fit.solve({ "pack_ruck" }, { lying = true })
		local function y(list: any, name: string): number
			return find(list, "pack_ruck", name).offset.Position.Y
		end
		assert(y(down, "UpperTorso_Fabric_Back") < y(up, "UpperTorso_Fabric_Back") - 0.3)
		near(y(down, "UpperTorso_Fabric_Front"), y(up, "UpperTorso_Fabric_Front"), 1e-6)
	end,
	["every rig lies on every armor"] = function()
		for _, armor in ofKind("armor") do
			for _, rig in ofKind("rig") do
				local front, back, up = moved({ rig, armor }, rig)
				local what = `{rig} on {armor}`
				assert(front >= 0 and front < 0.4 and back >= 0 and back < 0.4, `{what}: {front} {back}`)
				assert(up >= 0 and up < 0.43, `{what}: up {up}`)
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
			local body = { uniform = true, head = true, hair = true, beard = true }
			assert(body[shape.kind] or Items.get(id), `{id} has no item`)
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
	["every night vision picture fits on the screen and black covers the rest"] = function()
		for id, device in Vision.devices do
			assert(Shapes.get(id) and Items.get(id), id)
			for _, size in { { 1920, 1080 }, { 1024, 768 }, { 3440, 1440 }, { 600, 900 } } do
				local mask = Vision.mask(device, size[1], size[2])
				assert(mask.x >= 0 and mask.y >= 0 and mask.w > 0 and mask.h > 0, id)
				assert(mask.x + mask.w <= size[1] and mask.y + mask.h <= size[2], id)
				-- From the round corner to the corner of its box.
				assert(mask.stroke >= mask.corner * (math.sqrt(2) - 1), id)
			end
		end
	end,
	["night vision helps in the dark and hurts by day, a thermal sight sees the same"] = function()
		assert(Vision.daylight(12) == 1 and Vision.daylight(0) == 0 and Vision.daylight(23) == 0)
		local tube, heat = Vision.devices.hp_nvg_d31, Vision.devices.hp_thermal_mono
		local night, day = Vision.look(tube, 0), Vision.look(tube, 1)
		assert(night.exposure > 2 and day.exposure < night.exposure and day.contrast < night.contrast)
		assert(Vision.look(heat, 0).exposure > 0 and Vision.look(heat, 1).exposure == 0)
		assert(Vision.heat(nil) == 1 and Vision.heat(60) < 1 and Vision.heat(1000) == 0)
	end,
	["a slit hides more than a clear visor, and some of the view always stays"] = function()
		local slit, clear = Vision.hidden("hp_anvil_visor"), Vision.hidden("hp_hc4_visor")
		assert(slit > 0.2 and slit < 0.4 and clear == 0)
		assert(Vision.hidden("helmet_picket") == 0 and Vision.hidden("helmet_anvil") == 0)
		assert(Vision.visor({ "helmet_anvil", "hp_anvil_visor" }) == "hp_anvil_visor")
		assert(Vision.visor({ "hp_nvg_b7", "hp_strake_g24", "hp_mandible" }) == nil)
	end,
	["a visor only protects when it is down"] = function()
		local visor, picket = Items.get("hp_anvil_visor"), Items.get("helmet_picket")
		assert(Rules.armor(visor, true) == visor.armor and Rules.armor(visor, false) == nil)
		assert(table.find(Rules.armor(picket, true).covers, "face"))
		local open = Rules.armor(picket, false).covers
		assert(table.find(open, "face") == nil and table.find(open, "top"))
		local helmet = Items.get("helmet_varrow_hc")
		assert(Rules.armor(helmet, false) == helmet.armor)
	end,
	["the uniform list has every uniform there is a model for"] = function()
		assert(Uniforms.pick("uniform_field_emr") == "uniform_field_emr")
		assert(Uniforms.pick("nonsense") == Uniforms.DEFAULT and Uniforms.pick(nil) == Uniforms.DEFAULT)
		local enemies, own = {}, 0
		for _, uniform in Uniforms.list do
			enemies[uniform.id] = uniform.enemy
			own += if uniform.enemy then 0 else 1
		end
		for _, id in ofKind("uniform") do
			assert(Uniforms.has(id) ~= (enemies[id] == true), id) -- nobody can pick what only enemies wear
		end
		for _, uniform in Uniforms.list do
			assert(Shapes.get(uniform.id), uniform.id)
		end
		for _, size in { { 1920, 1080 }, { 1024, 768 }, { 1366, 768 } } do
			local wear, home = 0, 0
			for _, e in UniformLayout.solve(Uniforms.DEFAULT, size[1], size[2]) do
				assert(e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] and e.y + e.h <= size[2], e.text)
				wear += if e.action and e.action.name == "pick" then 1 else 0
				home += if e.action and e.action.arg == "raid" then 1 else 0
			end
			assert(wear == own - 1 and home == 1) -- all but the one they have on
		end
	end,
	["a player swings what they have, and a new item starts up"] = function()
		local world = Server.new()
		local Wear = world.load("Wear")
		Wear.start()
		local character = require("./instances").character(world.workspace)
		character:FindFirstChildOfClass("Humanoid").Health = 100
		local player: any = { UserId = 1, Character = character }
		table.insert(world.players, player)
		local visor = { uid = "v", id = "hp_anvil_visor" }
		local helmet: any = { uid = "h", id = "helmet_anvil", parts = { visor = visor } }
		Wear.follow(character, { uid = "p", id = "@person", parts = { helmet = helmet } } :: any)
		assert(character:GetAttribute("VisorDown") == nil)
		world.ask(player, "WearSwing", "nightVision")
		assert(character:GetAttribute("NightVisionDown") == nil, "there is no night vision")
		world.ask(player, "WearSwing", "visor")
		assert(character:GetAttribute("VisorDown") == true)
		world.ask(player, "WearSwing", "visor")
		assert(character:GetAttribute("VisorDown") == nil)
		world.pass(1)
		world.ask(player, "WearSwing", "visor")
		helmet.parts.visor = nil
		world.pass(0.5)
		assert(character:GetAttribute("VisorDown") == nil)
		world.ask(player, "WearSwing", { "visor" })
		-- Nobody holds an enemy's visor, so it comes down by itself.
		local enemy = require("./instances").character(world.workspace)
		helmet.parts.visor = visor
		Wear.follow(enemy, { uid = "e", id = "@person", parts = { helmet = helmet } } :: any)
		assert(enemy:GetAttribute("VisorDown") == true)
	end,
	["a helmet light goes on, off, and out with the helmet"] = function()
		local world = Server.new()
		local Wear = world.load("Wear")
		Wear.start()
		local character = require("./instances").character(world.workspace)
		character:FindFirstChildOfClass("Humanoid").Health = 100
		local player: any = { UserId = 1, Character = character }
		table.insert(world.players, player)
		local parts: any = {}
		Wear.follow(character, { uid = "p", id = "@person", parts = parts } :: any)
		world.ask(player, "WearSwing", "headLight")
		assert(character:GetAttribute("HeadLight") == nil, "there is no light")
		local light = { uid = "l", id = "hp_light_duo" }
		parts.helmet = { uid = "h", id = "helmet_varrow_hc", parts = { light = light } }
		world.ask(player, "WearSwing", "headLight")
		assert(character:GetAttribute("HeadLight") == "hp_light_duo")
		world.ask(player, "WearSwing", "headLight")
		assert(character:GetAttribute("HeadLight") == nil)
		world.pass(1)
		world.ask(player, "WearSwing", "headLight")
		parts.helmet = nil
		world.pass(0.5)
		assert(character:GetAttribute("HeadLight") == nil)
	end,
	["an emptied pack lies flatter, without a gap at its seam"] = function()
		for id, shape in Shapes.all do
			if shape.kind ~= "pack" then
				continue
			end
			local function reach(level: number?): (number, number)
				local near, far = math.huge, -math.huge
				for _, piece in Fit.solve({ id }, { packEmptied = level }) do
					local z = piece.offset.Z
					if piece.body == "UpperTorso" and z > 0.36 then
						near, far = math.min(near, z - piece.size.Z / 2), math.max(far, z + piece.size.Z / 2)
					end
				end
				return near, far
			end
			local near, far = reach()
			local seam, empty = reach(2)
			local _, half = reach(1)
			assert(math.abs(near - seam) < 1e-3, `{id}: a gap of {seam - near}`)
			assert(empty < half and half < far, `{id}: {far}, {half}, {empty}`)
			-- Not into the back of whoever wears it.
			assert(empty > 0.5, `{id} sinks in to {empty}`)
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
		assert(character:GetAttribute("Worn") == "helmet_varrow_hc,hp_strake_g24," .. Uniforms.DEFAULT)
		person.parts.rig = { uid = "r", id = "rig_split6" }
		world.pass(0.5)
		assert(table.find(Worn.read(character:GetAttribute("Worn")), "rig_split6"))
		Wear.follow(character, { uid = "b", id = "@person", parts = {} } :: any)
		assert(character:GetAttribute("Worn") == Uniforms.DEFAULT)
	end,
	["in the lobby a mannequin wears what you have on, and goes when you leave"] = function()
		local world = Server.new()
		local Wear = world.load("Wear")
		local follow, model = Wear.follow, nil :: any
		Wear.follow = function(character: any, ...)
			model = character
			follow(character, ...)
		end
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(1)
		assert(model and model.Name == "1", "no mannequin")
		world.ask(player, "Uniform", "uniform_drifter_work")
		world.pass(0.5)
		assert(table.find(Worn.read(model:GetAttribute("Worn")), "uniform_drifter_work"))
		world.saved.player_1.person.parts.rig = { uid = "r", id = "rig_split6" }
		world.pass(0.5)
		assert(table.find(Worn.read(model:GetAttribute("Worn")), "rig_split6"))
		world.quit(player)
		assert(model.Parent == nil, "it stayed")
	end,
	["everything worn has a light model with the same pieces"] = function()
		local plain = { head = true, hair = true, beard = true }
		local thin = { hp_cover_scrim = true } -- a net: fewer triangles would tear it
		for id, shape in Shapes.all do
			local light = Light[id]
			if light == nil then
				assert(
					plain[shape.kind] or thin[id],
					`{id} has no light model: run tools/wear/light.py with --list`
				)
				continue
			end
			local other = Shapes.get(light)
			assert(other, `{id}: {light} isn't a worn thing`)
			assert(Light[light] == light, `{light} isn't its own light model`)
			local names, count = {}, 0
			for _, piece in other.pieces do
				names[piece.name] = piece
			end
			for _, piece in shape.pieces do
				count += 1
				local same = names[piece.name]
				assert(same, `{light} has no {piece.name}, {id} does`)
				assert(
					(same.size - piece.size).Magnitude < 0.05,
					`{light} {piece.name} has another size than {id}`
				)
			end
			assert(count == #other.pieces, `{light} has more pieces than {id}`)
		end
		for id in Light do
			assert(Shapes.get(id), `{id} isn't a worn thing any more`)
		end
	end,
}
