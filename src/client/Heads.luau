--!strict
-- The human face of your soldier: a head made in Blender that lies over the
-- plain one, which has only a cartoon smile. Eren turned down the first face, so
-- nothing sets `source`, and the head is plain, without the smile, until a new
-- face is picked.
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
