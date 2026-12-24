--!nocheck
-- Runs in Studio as a temporary local plugin, never in the game. Only Studio can
-- work out the shape a mesh blocks people and shots with. This does it for every
-- open place that has our models and says in a small window when the place can be
-- published.
--
-- tools/upload/ids.py finish puts it into the plugins folder.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SLICE = 0.03 -- seconds of work between two frames, so Studio stays usable

local shelf = ReplicatedStorage:FindFirstChild("Assets")
if shelf == nil or not RunService:IsEdit() then
	return
end

local info = DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, true, true, 420, 120, 420, 120)
local window = plugin:CreateDockWidgetPluginGuiAsync("FinishPlace", info)
window.Title = "Getting this place ready"
local label = Instance.new("TextLabel")
label.Size = UDim2.fromScale(1, 1)
label.TextSize = 20
label.TextWrapped = true
label.BackgroundColor3 = Color3.fromRGB(24, 24, 24)
label.TextColor3 = Color3.fromRGB(235, 220, 180)
label.Parent = window

-- Everything that isn't a prop is only held, worn or looked at: a box will do.
local SHAPES = {
	hull = Enum.CollisionFidelity.Hull,
	exact = Enum.CollisionFidelity.PreciseConvexDecomposition,
	window = Enum.CollisionFidelity.PreciseConvexDecomposition,
}
local todo = {}
for _, part in shelf:GetDescendants() do
	if part:IsA("MeshPart") then
		local model = part:FindFirstAncestorOfClass("Model")
		local shape = SHAPES[model and model:GetAttribute("Collide") or ""] or Enum.CollisionFidelity.Box
		if part.CollisionFidelity ~= shape then
			table.insert(todo, { part = part, shape = shape })
		end
	end
end

local failed = 0
local since = os.clock()
for i, job in todo do
	local part = job.part
	local ok, problem = pcall(function()
		part.CollisionFidelity = job.shape
	end)
	if not ok then
		failed += 1
		warn(`GLPLACE {part:GetFullName()}: {problem}`)
	end
	if os.clock() - since > SLICE then
		label.Text = `Please wait: {i} of {#todo}`
		task.wait()
		since = os.clock()
	end
end

label.Text = if failed == 0
	then "Ready. Now: File > Publish to Roblox As"
	else `{failed} shapes didn't work. Please tell Claude before publishing.`
print(`GLPLACE done, {#todo} shapes, {failed} failed`)
