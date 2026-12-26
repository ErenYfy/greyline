--!strict
-- The human face of your soldier: a head made in Blender that lies over the
-- plain one, which has only a cartoon smile. It isn't uploaded yet; until then
-- `source` is only set in test places, and without it the head has no face.
local Heads = {}

Heads.source = nil :: MeshPart? -- as big as the head, around its middle

-- Changes `head` and returns what has to be put exactly where it is.
function Heads.over(head: BasePart): MeshPart?
	for _, thing in head:GetChildren() do
		if thing:IsA("Decal") then
			thing:Destroy()
		end
	end
	local source = Heads.source
	if source == nil then
		return nil
	end
	local face = source:Clone()
	face.Name = "Face"
	face.CanCollide, face.CanQuery, face.CanTouch = false, false, false
	head.Transparency = 1
	head.CastShadow = false
	return face
end

return Heads
