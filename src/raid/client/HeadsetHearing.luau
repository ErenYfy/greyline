--!strict
-- The worn headset's `hearing` applied to the local player's sound: the
-- Profile from Hearing.forHeadset becomes the volume and the
-- EqualizerSoundEffect / CompressorSoundEffect of Audio's two SoundGroups.
-- Re-applied whenever the inventory view changes the headset slot; taking
-- the headset off goes back to bare ears (no effects, volume 1). Ear pro
-- fitted on the worn helmet counts as the headset (GearMods.hearingDefId):
-- the part's item carries the same `hearing` value.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Hearing = require(ReplicatedStorage.Shared.Hearing)
local Items = require(ReplicatedStorage.Shared.Items)
local Types = require(ReplicatedStorage.Shared.Types)
local Audio = require(script.Parent.Audio)

type InventoryLike = { slots: { [string]: Types.ItemInstance }? }

local HeadsetHearing = {}

local EQ_NAME = "HeadsetEq"
local COMPRESSOR_NAME = "HeadsetCompressor"

-- "" = nothing applied yet; otherwise the headset def id (or "none").
local applied = ""

local function setEq(group: SoundGroup, eq: Hearing.Eq?)
	local existing = group:FindFirstChild(EQ_NAME)
	if eq == nil then
		if existing ~= nil then
			existing:Destroy()
		end
		return
	end
	local effect = if existing ~= nil and existing:IsA("EqualizerSoundEffect")
		then existing
		else Instance.new("EqualizerSoundEffect")
	effect.Name = EQ_NAME
	effect.LowGain = eq.low
	effect.MidGain = eq.mid
	effect.HighGain = eq.high
	effect.Parent = group
end

local function setCompressor(group: SoundGroup, c: Hearing.Compressor?)
	local existing = group:FindFirstChild(COMPRESSOR_NAME)
	if c == nil then
		if existing ~= nil then
			existing:Destroy()
		end
		return
	end
	local effect = if existing ~= nil and existing:IsA("CompressorSoundEffect")
		then existing
		else Instance.new("CompressorSoundEffect")
	effect.Name = COMPRESSOR_NAME
	effect.Threshold = c.threshold
	effect.Ratio = c.ratio
	effect.Attack = c.attack
	effect.Release = c.release
	effect.GainMakeup = c.makeup
	effect.Parent = group
end

local function applyChannel(channel: Hearing.Channel, p: Hearing.ChannelProfile)
	local group = Audio.group(channel)
	group.Volume = p.volume
	setEq(group, p.eq)
	setCompressor(group, p.compressor)
end

-- Applies the profile of the headset in `defId` (nil = none worn).
function HeadsetHearing.apply(defId: string?)
	local key = defId or "none"
	if key == applied then
		return
	end
	applied = key
	local profile = Hearing.forHeadset(if defId ~= nil then Items.get(defId) else nil)
	applyChannel("quiet", profile.quiet)
	applyChannel("loud", profile.loud)
end

-- From an inventory view (InventoryUpdated / GetInventory).
function HeadsetHearing.setInventory(view: InventoryLike)
	local slots = view.slots
	HeadsetHearing.apply(if slots ~= nil then GearMods.hearingDefId(slots) else nil)
end

return HeadsetHearing
