--!strict
-- How a worn headset changes what the local player hears. Pure module (plain
-- numbers), so Lune tests cover it; RaidHearing (client) turns a Profile into
-- SoundGroup volumes and EqualizerSoundEffect / CompressorSoundEffect.
--
-- Every game sound goes into one of two channels (Audio.luau):
--   "quiet"  footsteps, distant gunfire (mid / far tiers), impacts, flybys'
--            whiz, weapon handling: what an amplified headset lifts
--   "loud"   gunfire close by (near tier, own shots and their tails) and the
--            supersonic crack: what hearing protection shuts down
--
-- From the headset's `hearing` (ItemDef, 1 = bare ears):
--   > 1  electronic ear protection / comms: the quiet channel is louder and
--        brighter in the mids (footsteps), the loud channel is compressed
--        hard so a shot never blasts
--   < 1  passive ear defenders: everything is duller (high cut), the quiet
--        channel a little quieter, gunfire much quieter
--   = 1  (or no headset) unchanged

local Types = require("./Types")

export type Channel = "quiet" | "loud"

-- EqualizerSoundEffect gains, dB.
export type Eq = { low: number, mid: number, high: number }

-- CompressorSoundEffect settings (dB, ratio, seconds).
export type Compressor = {
	threshold: number,
	ratio: number,
	attack: number,
	release: number,
	makeup: number,
}

export type ChannelProfile = {
	volume: number, -- SoundGroup.Volume
	eq: Eq?,
	compressor: Compressor?,
}

export type Profile = { quiet: ChannelProfile, loud: ChannelProfile }

local Hearing = {}

-- Roblox ranges for the effect properties.
local EQ_MIN, EQ_MAX = -80, 10
local THRESHOLD_MIN, THRESHOLD_MAX = -60, 0
local RATIO_MIN, RATIO_MAX = 1, 50

-- No headset, or one that leaves hearing as it is.
Hearing.BARE = table.freeze({
	quiet = table.freeze({ volume = 1 }),
	loud = table.freeze({ volume = 1 }),
}) :: Profile

local function eq(low: number, mid: number, high: number): Eq
	return {
		low = math.clamp(low, EQ_MIN, EQ_MAX),
		mid = math.clamp(mid, EQ_MIN, EQ_MAX),
		high = math.clamp(high, EQ_MIN, EQ_MAX),
	}
end

-- The hearing multiplier of a worn headset def (nil = bare ears).
function Hearing.multiplierOf(def: Types.ItemDef?): number
	if def == nil or def.category ~= "Headset" then
		return 1
	end
	return def.hearing or 1
end

-- Sound settings for a hearing multiplier.
function Hearing.profile(hearing: number): Profile
	local amp = math.clamp(hearing, 0.5, 2) - 1
	if math.abs(amp) < 1e-3 then
		return Hearing.BARE
	end
	if amp > 0 then
		-- Amplified: +0.4 (the best headset) lifts quiet sounds by 60 % and
		-- the mids (footsteps) by ~5 dB; a shot is squashed above -28 dB.
		return {
			quiet = {
				volume = 1 + amp * 1.5,
				eq = eq(-amp * 5, amp * 12, amp * 8),
			},
			loud = {
				volume = 0.8,
				compressor = {
					threshold = math.clamp(-20 - amp * 20, THRESHOLD_MIN, THRESHOLD_MAX),
					ratio = math.clamp(6 + amp * 20, RATIO_MIN, RATIO_MAX),
					attack = 0.002,
					release = 0.25,
					makeup = 0,
				},
			},
		}
	end
	-- Passive: -0.2 (foam muffs) cuts the highs by 10 dB and gunfire to ~45 %.
	local cut = -amp
	return {
		quiet = {
			volume = 1 - cut,
			eq = eq(0, -cut * 15, -cut * 50),
		},
		loud = {
			volume = math.clamp(1 - cut * 2.75, 0.3, 1),
			eq = eq(0, -cut * 15, -cut * 50),
		},
	}
end

-- The profile for what is in the headset slot (nil = nothing worn).
function Hearing.forHeadset(def: Types.ItemDef?): Profile
	return Hearing.profile(Hearing.multiplierOf(def))
end

-- Channel of a gunshot or its tail by distance tier (SoundBank.tier).
function Hearing.gunshotChannel(tier: string): Channel
	return if tier == "near" then "loud" else "quiet"
end

-- Channel of a SoundBank key: near gunshots and the supersonic crack are
-- loud, the rest quiet. Tails carry no tier: Audio passes the shot's.
function Hearing.channelFor(key: string): Channel
	if key == "crack" then
		return "loud"
	end
	if string.sub(key, 1, 4) == "gun." and string.sub(key, -5) == ".near" then
		return "loud"
	end
	return "quiet"
end

return table.freeze(Hearing)
