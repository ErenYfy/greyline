--!strict
-- The traders as people, and a drifter: the body everybody has, in their own
-- clothes, for client/Figure to copy. Made here from your own soldier in
-- ReplicatedStorage.Mannequins, so the server doesn't have to send any. Squad mates
-- are the ones the server made for them, called by their user id.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local Items = require(ReplicatedStorage.Shared.Items)
local LootRoll = require(ReplicatedStorage.Shared.Inventory.LootRoll)
local Soldier = require(ReplicatedStorage.Shared.Wear.Soldier)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)
local Written = require(ReplicatedStorage.Shared.Gunsmith.Written)

local Keepers = {}

-- `soldier` is face, skin, hair, its colour and beard, for games that have those.
local OUTFITS: { [string]: { worn: { string }, soldier: string, gun: string? } } = {
	quartermaster = { worn = { "hat_beret", "uniform_field_wood" }, soldier = "old,3,none,9,moustache" },
	ilse = {
		worn = { "armband_white", "eyes_ostrin_roamer", "uniform_field_ucp" },
		soldier = "sharp,2,knot,5,none",
	},
	tinker = { worn = { "hat_watchcap", "uniform_drifter_work" }, soldier = "worn,5,none,1,full" },
	broker = { worn = { "eyes_ostrin_navigator", "uniform_combat_black" }, soldier = "calm,3,swept,1,none" },
	-- One of many: what one gets for a run is thrown anew each time (server/Drifters).
	drifter = {
		worn = { "hat_ushanka", "face_hollowmere_bala", "rig_grimwald_lifchik", "uniform_drifter_hoodie" },
		soldier = "worn,4,none,1,full",
		gun = "vk74_stray",
	},
}

local made: { [string]: Model } = {}
local guns: { [string]: Items.Item } = {}

local function mate(who: string): Model?
	local folder = ReplicatedStorage:FindFirstChild("Mannequins")
	local model = folder and folder:FindFirstChild(who)
	return if model and model:IsA("Model") then model else nil
end

-- Whether they stand behind their table with empty hands.
function Keepers.trades(who: string): boolean
	local outfit = OUTFITS[who]
	return outfit ~= nil and outfit.gun == nil
end

-- What they have in their hands. Only for looking at.
function Keepers.gun(who: string): Items.Item?
	local outfit = OUTFITS[who]
	if outfit == nil then
		local model = mate(who)
		local text = model and model:GetAttribute("Gun")
		return if type(text) == "string" then Written.read(text) else nil
	end
	local id = outfit.gun
	if id == nil or guns[who] then
		return guns[who]
	end
	local count = 0
	local function uid(): string
		count += 1
		return `{who}_{count}`
	end
	local gun = Inventory.new(id, uid())
	Gunsmith.factory(gun, uid)
	local magazine = LootRoll.magazineFor(id)
	if magazine then
		gun.parts = gun.parts or {}
		(gun.parts :: any).magazine = Inventory.new(magazine.id, uid())
	end
	guns[who] = gun
	return gun
end

-- The dressed body of a trader, or nil while your own isn't here to copy.
function Keepers.body(trader: string): Model?
	local outfit = OUTFITS[trader]
	if outfit == nil then
		return mate(trader)
	elseif made[trader] then
		return made[trader]
	end
	local folder = ReplicatedStorage:FindFirstChild("Mannequins")
	local own = if folder then folder:FindFirstChild(tostring(Players.LocalPlayer.UserId)) else nil
	if folder == nil or own == nil then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = `trader_{trader}`
	for name in Soldier.SIZES do
		local part = own:FindFirstChild(name)
		if part == nil or not part:IsA("BasePart") then
			model:Destroy()
			return nil -- its parts are still arriving
		end
		local copy = part:Clone()
		copy.LocalTransparencyModifier = 0
		copy.Transparency = 0
		copy.Parent = model
	end
	model:SetAttribute("Trader", trader)
	model:SetAttribute("Soldier", outfit.soldier)
	model:SetAttribute("Worn", Worn.write(outfit.worn))
	model:AddTag("Soldier")
	model.Parent = folder
	made[trader] = model
	return model
end

return Keepers
