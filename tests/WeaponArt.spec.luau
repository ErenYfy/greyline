--!strict
local WeaponArt = require("../src/shared/WeaponArt")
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
			T.truthy(WeaponArt.FACTORY_NOT_IN_ART.optic_gale_ring, "gale ring listed")
			T.falsy(
				WeaponArt.bakedInWeapon("optic_gale_ring", true, "optic", "optic", { optic = true }),
				"gale ring drawn"
			)
		end,
	},
}
