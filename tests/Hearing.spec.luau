--!strict
local Hearing = require("../src/shared/Hearing")
local Items = require("../src/shared/Items")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

local function headsets(): { Types.ItemDef }
	local list = {}
	for _, def in Items.all() do
		if def.category == "Headset" then
			table.insert(list, def)
		end
	end
	return list
end

local function inRange(p: Hearing.ChannelProfile, label: string)
	T.truthy(p.volume > 0 and p.volume <= 10, `{label} volume`)
	local eq = p.eq
	if eq ~= nil then
		for _, g in { eq.low, eq.mid, eq.high } do
			T.truthy(g >= -80 and g <= 10, `{label} eq gain`)
		end
	end
	local c = p.compressor
	if c ~= nil then
		T.truthy(c.threshold >= -60 and c.threshold <= 0, `{label} threshold`)
		T.truthy(c.ratio >= 1 and c.ratio <= 50, `{label} ratio`)
		T.truthy(c.attack >= 0.001 and c.attack <= 1, `{label} attack`)
		T.truthy(c.release >= 0.001 and c.release <= 5, `{label} release`)
		T.truthy(c.makeup >= 0 and c.makeup <= 30, `{label} makeup`)
	end
end

return {
	{
		name = "no headset or an unchanged one leaves hearing bare",
		run = function()
			T.eq(Hearing.forHeadset(nil), Hearing.BARE)
			T.eq(Hearing.profile(1), Hearing.BARE)
			T.eq(Hearing.forHeadset(Items.get("headset_tap1")), Hearing.BARE, "radio earpiece")
			-- Only headsets count.
			T.eq(Hearing.multiplierOf(Items.get("melee_k4")), 1)
			T.eq(Hearing.BARE.quiet.eq, nil)
			T.eq(Hearing.BARE.loud.compressor, nil)
		end,
	},
	{
		name = "every headset gives settings inside the effects' ranges",
		run = function()
			local list = headsets()
			T.truthy(#list >= 5, "headsets")
			for _, def in list do
				T.truthy(def.hearing ~= nil, `{def.id} has hearing`)
				local p = Hearing.forHeadset(def)
				inRange(p.quiet, `{def.id} quiet`)
				inRange(p.loud, `{def.id} loud`)
			end
			-- Extremes clamp.
			inRange(Hearing.profile(5).quiet, "huge")
			inRange(Hearing.profile(5).loud, "huge")
			inRange(Hearing.profile(0).quiet, "zero")
			inRange(Hearing.profile(0).loud, "zero")
		end,
	},
	{
		name = "amplified headsets lift quiet sounds and compress gunfire, more for better ones",
		run = function()
			local hush = Hearing.forHeadset(Items.get("headset_hush3"))
			local ridge = Hearing.forHeadset(Items.get("headset_ridgeline"))
			T.truthy(hush.quiet.volume > 1, "louder footsteps")
			T.truthy(ridge.quiet.volume > hush.quiet.volume, "better headset hears more")
			local eq = assert(ridge.quiet.eq, "ridge.quiet.eq missing")
			T.truthy(eq.mid > 0 and eq.high > 0, "brighter")
			local a = assert(hush.loud.compressor, "hush.loud.compressor missing")
			local b = assert(ridge.loud.compressor, "ridge.loud.compressor missing")
			T.truthy(b.threshold < a.threshold and b.ratio > a.ratio, "harder compression")
			T.truthy(ridge.loud.volume <= 1, "gunfire never louder")
		end,
	},
	{
		name = "passive muffs dull everything and cut gunfire hardest",
		run = function()
			local shell = Hearing.forHeadset(Items.get("headset_shell"))
			T.truthy(shell.quiet.volume < 1, "quieter")
			T.truthy(shell.loud.volume < shell.quiet.volume, "gunfire cut more")
			local eq = assert(shell.quiet.eq, "shell.quiet.eq missing")
			T.truthy(eq.high < -5, "highs muffled")
			T.eq(shell.loud.compressor, nil)
		end,
	},
	{
		name = "close gunfire and cracks are loud, the rest quiet",
		run = function()
			T.eq(Hearing.gunshotChannel("near"), "loud")
			T.eq(Hearing.gunshotChannel("mid"), "quiet")
			T.eq(Hearing.gunshotChannel("far"), "quiet")
			T.eq(Hearing.channelFor("gun.generic.near"), "loud")
			T.eq(Hearing.channelFor("gun.p9_warden.supp.near"), "loud")
			T.eq(Hearing.channelFor("gun.generic.far"), "quiet")
			T.eq(Hearing.channelFor("crack"), "loud")
			T.eq(Hearing.channelFor("whiz"), "quiet")
			T.eq(Hearing.channelFor("step.concrete"), "quiet")
			T.eq(Hearing.channelFor("impact.flesh"), "quiet")
			T.eq(Hearing.channelFor("foley.melee_swing"), "quiet")
		end,
	},
}
