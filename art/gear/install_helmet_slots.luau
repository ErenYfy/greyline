-- Studio Command Bar. Select one prepared base helmet in its rest pose.
-- Paste its rig.json between the delimiters. Positions use Head-relative
-- metres. The prepared mesh pivot is the Head centre.
local json = [==[
]==]
local rig = game:GetService("HttpService"):JSONDecode(json)
local selection = game:GetService("Selection"):Get()
assert(#selection == 1 and selection[1].Name == rig.item, "Select the matching base helmet")
local model = selection[1]
for slot, spec in pairs(rig.attachments) do
    local mesh = model:FindFirstChild(spec.parent, true)
    assert(mesh and mesh:IsA("MeshPart"), spec.parent)
    local mount = mesh:FindFirstChild(slot) or Instance.new("Attachment")
    assert(mount:IsA("Attachment"), slot)
    mount.Name = slot
    local p = spec.position
    mount.CFrame = mesh.PivotOffset * CFrame.new(Vector3.new(p[1], p[2], p[3]) / rig.studM)
    mount.Parent = mesh
end
