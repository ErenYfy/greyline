--!strict
local Items = require("../src/shared/Items")
local WeaponArt = require("../src/shared/WeaponArt")
local WeaponMods = require("../src/shared/WeaponMods")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

return {
	{
		name = "every weapon Mount_<slot> point becomes a Handle attachment",
		run = function()
			for _, key in { "Mount_optic", "Mount_barrel", "Mount_mount", "Mount_dustcover", "Mount_gastube" } do
				T.eq(WeaponArt.attachmentName(key), key, key)
			end
			for _, key in { "Mount_pistolgrip", "Mount_bipod", "Mount_rail_left", "Mount_rail_bottom" } do
				T.eq(WeaponArt.attachmentName(key), key, key)
			end
			T.eq(WeaponArt.attachmentName("PistolGrip"), "RightGrip", "PistolGrip")
			T.eq(WeaponArt.attachmentName("Handguard"), "LeftGrip", "Handguard")
			T.eq(WeaponArt.attachmentName("Muzzle"), "Muzzle", "Muzzle")
			for _, key in { "Trigger", "RearAperture", "FrontPost", "Mount", "Mount_", "MountX" } do
				T.eq(WeaponArt.attachmentName(key), nil, key)
			end
		end,
	},
	{
		name = "part child slot points pass through on the part",
		run = function()
			for _, key in
				{ "Mount_rail_top", "Mount_muzzle", "Mount_optic", "Mount_piggyback", "Mount_buttpad" }
			do
				T.eq(WeaponArt.modAttachmentName(key), key, key)
			end
			for _, key in { "Muzzle", "LeftGrip", "Light", "Laser" } do
				T.eq(WeaponArt.modAttachmentName(key), key, key)
			end
			-- Mount is the Base's own frame; the eye points become AimPoint.
			for _, key in { "Mount", "EyeRear", "EyeFront" } do
				T.eq(WeaponArt.modAttachmentName(key), nil, key)
			end
		end,
	},
	{
		name = "looks by exact name, then material suffix, then dark steel",
		run = function()
			T.eq(WeaponArt.lookOf("Receiver"), WeaponArt.LOOKS.Receiver, "Receiver")
			T.eq(WeaponArt.lookOf("Magazine"), WeaponArt.LOOKS.Magazine, "Magazine")
			local s = WeaponArt.SUFFIX_LOOKS
			T.eq(WeaponArt.lookOf("Handguard_Wood"), s.Wood, "Handguard_Wood")
			T.eq(WeaponArt.lookOf("Stock_Poly"), s.Poly, "Stock_Poly")
			T.eq(WeaponArt.lookOf("Pad_Rubber"), s.Rubber, "Pad_Rubber")
			T.eq(WeaponArt.lookOf("Grip_Olive"), s.Olive, "Grip_Olive")
			T.eq(WeaponArt.lookOf("Stock_Tan"), s.Tan, "Stock_Tan")
			T.eq(WeaponArt.lookOf("Stock_Poly_Rear"), s.Poly, "suffix not last")
			T.eq(WeaponArt.lookOf("Wood"), WeaponArt.DEFAULT_LOOK, "no underscore")
			T.eq(WeaponArt.lookOf("Barrel"), WeaponArt.DEFAULT_LOOK, "Barrel")
			T.eq(WeaponArt.lookOf("Stock_Woodish"), WeaponArt.DEFAULT_LOOK, "whole word only")
			T.eq(s.Wood.material, "Wood", "wood material")
		end,
	},
	{
		name = "rig groups map to slots: muzzleDevice and irons by slot name",
		run = function()
			T.eq(WeaponArt.groupFor("stock", "stock"), "stock", "stock")
			T.eq(WeaponArt.groupFor("barrel/gasblock", "gasblock"), "barrel/gasblock", "nested")
			T.eq(WeaponArt.groupFor("muzzle", "muzzle"), "muzzleDevice", "muzzle")
			T.eq(WeaponArt.groupFor("barrel/muzzle", "muzzle"), "muzzleDevice", "muzzle on barrel")
			T.eq(WeaponArt.groupFor("irons", "irons"), "irons", "irons")
		end,
	},
	{
		name = "factory parts baked into the weapon art skip their Mods art",
		run = function()
			local groups = { handguard = true, stock = true, muzzleDevice = true }
			T.truthy(
				WeaponArt.bakedInWeapon("hg_vk_poly", true, "handguard", "handguard", groups),
				"baked hg"
			)
			T.truthy(
				WeaponArt.bakedInWeapon("fh_vp54", true, "barrel/muzzle", "muzzle", groups),
				"baked muzzle"
			)
			-- Swapped slot: drawn from its art.
			T.falsy(WeaponArt.bakedInWeapon("hg_vk_wood", false, "handguard", "handguard", groups), "swapped")
			-- Group not in the art: drawn.
			T.falsy(WeaponArt.bakedInWeapon("bar_x", true, "barrel", "barrel", groups), "no group")
			-- Factory parts the art leaves out are always drawn.
			T.truthy(WeaponArt.FACTORY_NOT_IN_ART.optic_ridge_6x, "B-338 scope listed")
			T.falsy(
				WeaponArt.bakedInWeapon("optic_ridge_6x", true, "optic", "optic", { optic = true }),
				"B-338 scope drawn"
			)
			-- The BX-P57's ring sight is part of its art.
			T.truthy(
				WeaponArt.bakedInWeapon("optic_gale_ring", true, "optic", "optic", { optic = true }),
				"gale ring baked"
			)
		end,
	},
	{
		name = "every rig belongs to a real item and has its required points",
		run = function()
			local function inBox(id: string, rig: WeaponArt.Rig)
				for key, p in rig.points do
					for axis = 1, 3 do
						T.truthy(rig.bboxMin[axis] < rig.bboxMax[axis], `{id} box axis {axis}`)
						-- Iron sight tips may stand above the box (B-338 ridge sights).
						if key ~= "RearAperture" and key ~= "FrontPost" then
							T.truthy(
								p[axis] >= rig.bboxMin[axis] - 1e-3 and p[axis] <= rig.bboxMax[axis] + 1e-3,
								`{id} {key} axis {axis} in box`
							)
						end
					end
				end
			end
			for _, id in WeaponArt.weaponIds() do
				T.truthy(Weapons.get(id) ~= nil, `{id} is a weapon`)
				local rig = WeaponArt.get(id) :: WeaponArt.Rig
				for _, key in { "Muzzle", "PistolGrip", "Handguard", "Trigger" } do
					T.truthy(rig.points[key] ~= nil, `{id} {key}`)
				end
				inBox(id, rig)
			end
			for _, id in WeaponArt.modIds() do
				T.truthy(WeaponMods.get(id) ~= nil, `{id} is a weapon part`)
				local rig = WeaponArt.getMod(id) :: WeaponArt.Rig
				inBox(id, rig)
			end
			for _, id in WeaponArt.magIds() do
				local def = Items.get(id)
				T.truthy(def ~= nil and def.category == "Magazine", `{id} is a magazine`)
				local rig = WeaponArt.getMag(id) :: WeaponArt.Rig
				local mount = rig.points.Mount
				T.truthy(mount ~= nil, `{id} Mount`)
				-- Mount = feed lips = origin, body hanging below it.
				T.eq(mount[3], 0, `{id} Mount at the top`)
				T.truthy(rig.bboxMax[3] <= 1e-3 and rig.bboxMin[3] < -0.05, `{id} hangs -Z`)
				inBox(id, rig)
			end
		end,
	},
	{
		name = "batch 2 art: VK-74 and T9 rigs, their parts and mags",
		run = function()
			for _, id in { "vk74_stray", "t9_hornet" } do
				T.truthy(WeaponArt.get(id) ~= nil, id)
			end
			for _, id in { "hg_vk_poly", "stock_vk_poly", "mount_claw_hornet" } do
				T.truthy(WeaponArt.getMod(id) ~= nil, id)
			end
			for _, id in { "mag_vk74_30", "mag_vk74_45", "mag_t9_15", "mag_t9_30", "mag_t9_50" } do
				T.truthy(WeaponArt.getMag(id) ~= nil, id)
			end
			-- The claw carries the optic; the VK stock carries the butt pad.
			T.truthy((WeaponArt.getMod("mount_claw_hornet") :: WeaponArt.Rig).points.Mount_optic ~= nil)
			T.truthy((WeaponArt.getMod("stock_vk_poly") :: WeaponArt.Rig).points.Mount_buttpad ~= nil)
			-- The VK-74's factory handguard and stock are baked: their Mods
			-- art is skipped while factory, drawn once swapped onto it.
			local groups: { [string]: boolean } = {}
			for _, path in (WeaponArt.get("vk74_stray") :: WeaponArt.Rig).groups or {} do
				groups[path] = true
			end
			T.eq(WeaponArt.bakedInWeapon("hg_vk_poly", true, "handguard", "handguard", groups), true)
			T.eq(WeaponArt.bakedInWeapon("stock_vk_poly", true, "stock", "stock", groups), true)
			T.eq(WeaponArt.bakedInWeapon("hg_vk_poly", false, "handguard", "handguard", groups), false)
		end,
	},
}
