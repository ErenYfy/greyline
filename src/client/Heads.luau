--!strict
-- Roblox's own head has a cartoon smile. Makes a copy of it plain; the soldier's
-- real head is a piece of what they wear (client/Wear) and lies over it.
local Soldier = require(game:GetService("ReplicatedStorage").Shared.Wear.Soldier)

local Heads = {}

function Heads.plain(head: BasePart)
	-- The smile can be a picture on the block, its surface or its own texture,
	-- which also hides the skin.
	for _, thing in head:GetDescendants() do
		if thing:IsA("Decal") or thing:IsA("SurfaceAppearance") or thing:IsA("FaceControls") then
			thing:Destroy()
		end
	end
	if head:IsA("MeshPart") then
		head.TextureID = ""
	end
	head.Color = Soldier.SKIN
end

return Heads
