--!strict
-- The server only tells about things to find nearby, so a cheat can't show
-- where everything lies. This keeps a part for each, as server/Loot has them,
-- with the thing itself on it (client/Lying).
local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local Containers = require("./Containers")
local Lying = require("./Lying")

local LootNear = {}

type Thing = { item: string, at: CFrame, look: string?, box: Model? }

function LootNear.start()
	local folder = Instance.new("Folder")
	folder.Name = "Loot"
	folder.Parent = workspace
	local parts: { [string]: Part } = {}
	Net.event("LootNear").OnClientEvent:Connect(function(near: { [string]: Thing }, gone: { string })
		for _, uid in gone do
			if parts[uid] then
				parts[uid]:Destroy()
				parts[uid] = nil
			end
		end
		for uid, thing in near do
			if parts[uid] then
				parts[uid]:Destroy()
			end
			local part = Instance.new("Part")
			part.Name = thing.item
			part.Size = Vector3.new(1, 0.4, 1)
			part.CFrame = thing.at
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Transparency = 1
			part:SetAttribute("Root", uid)
			part:SetAttribute("Item", thing.item)
			part:AddTag("Loot")
			part.Parent = folder
			parts[uid] = part
			if thing.box then
				Containers.link(part, thing.box)
			end
			Lying.put(part, thing.item, thing.look)
		end
	end)
end

return LootNear
