--!strict
-- Who a shot or a blow is meant for, and where this screen draws them: the
-- server looks up when they stood there (server/Rewind).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Aimed = {}

local WIDE = 12 -- studs beside the line that still count

-- The body nearest to this line, or nothing.
function Aimed.at(from: Vector3, direction: Vector3): (Model?, Vector3?)
	local own = Players.LocalPlayer.Character
	local best: Model?, place: Vector3?, least = nil, nil, WIDE
	for _, body in CollectionService:GetTagged("Soldier") do
		local root = if body ~= own then body:FindFirstChild("HumanoidRootPart") else nil
		if root == nil or not root:IsA("BasePart") then
			continue
		end
		local away = root.Position - from
		local along = away:Dot(direction)
		local off = (away - direction * along).Magnitude
		if along > 0 and off < least then
			best, place, least = body :: Model, root.Position, off
		end
	end
	return best, place
end

return Aimed
