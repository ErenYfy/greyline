--!strict
local SoundBank = require("../src/shared/SoundBank")
local T = require("./TestKit")

return {
	{
		name = "every weapon has every gunshot tier and a suppressed variant",
		run = function()
			for _, weaponId in SoundBank.WEAPONS do
				for _, tier in SoundBank.TIERS do
					T.truthy(SoundBank.get(`gun.{weaponId}.{tier}`), `{weaponId} {tier}`)
					T.truthy(SoundBank.get(`gun.{weaponId}.supp.{tier}`), `{weaponId} supp {tier}`)
				end
			end
		end,
	},
	{
		name = "ids are empty (upload later) or built-in client files",
		run = function()
			for _, key in SoundBank.keys() do
				local entry = SoundBank.get(key)
				T.truthy(entry, key)
				local id = (entry :: SoundBank.Entry).id
				T.truthy(id == "" or string.sub(id, 1, 18) == "rbxasset://sounds/", `{key} id {id}`)
				T.truthy((entry :: SoundBank.Entry).volume > 0, `{key} volume`)
			end
		end,
	},
	{
		name = "distance tiers",
		run = function()
			T.eq(SoundBank.tier(10), "near")
			T.eq(SoundBank.tier(SoundBank.TIER_NEAR + 1), "mid")
			T.eq(SoundBank.tier(SoundBank.TIER_MID + 1), "far")
		end,
	},
	{
		name = "lookup keys always exist",
		run = function()
			T.truthy(SoundBank.get(SoundBank.gunshotKey("ar556_sentry", false, "near")), "shot")
			T.truthy(SoundBank.get(SoundBank.gunshotKey("nope", true, "far")), "fallback")
			for _, indoor in { true, false } do
				for _, supp in { true, false } do
					T.truthy(SoundBank.get(SoundBank.tailKey(indoor, supp)), "tail")
				end
			end
			for _, material in { "Concrete", "Grass", "Water", "Metal", "Unknown" } do
				T.truthy(SoundBank.get(SoundBank.footstepKey(material)), `step {material}`)
				T.truthy(SoundBank.get(SoundBank.impactKey(material, false)), `impact {material}`)
			end
			T.truthy(SoundBank.get(SoundBank.impactKey("Concrete", true)), "flesh")
			T.truthy(SoundBank.playable("step.concrete"), "built-in footstep")
			T.falsy(SoundBank.playable("crack"), "crack needs an upload")
		end,
	},
}
