--!strict
-- The traders as people: the body everybody has, in their own clothes, for
-- client/Figure to copy. Made here from your own soldier in
-- ReplicatedStorage.Mannequins, so the server doesn't have to send any.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Soldier = require(ReplicatedStorage.Shared.Wear.Soldier)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local Keepers = {}

-- `soldier` is face, skin, hair, its colour and beard, for games that have those.
local OUTFITS: { [string]: { worn: { string }, soldier: string } } = {
	quartermaster = { worn = { "hat_beret", "uniform_field_wood" }, soldier = "old,3,none,9,moustache" },
	ilse = {
		worn = { "armband_white", "eyes_ostrin_roamer", "uniform_field_ucp" },
		soldier = "sharp,2,knot,5,none",
	},
	tinker = { worn = { "hat_watchcap", "uniform_drifter_work" }, soldier = "worn,5,none,1,full" },
	broker = { worn = { "eyes_ostrin_navigator", "uniform_combat_black" }, soldier = "calm,3,swept,1,none" },
}

local made: { [string]: Model } = {}

-- The dressed body of a trader, or nil while your own isn't here to copy.
function Keepers.body(trader: string): Model?
	local outfit = OUTFITS[trader]
	if made[trader] or outfit == nil then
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
