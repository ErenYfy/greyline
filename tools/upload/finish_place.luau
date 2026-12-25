--!nocheck
-- Runs in Studio as a temporary local plugin, never in the game. Only Studio can
-- work out the shape a mesh blocks people and shots with. This does it for every
-- open place that has our models and says in a small window when the place can be
-- published.
--
-- tools/upload/ids.py finish puts it into the plugins folder.

local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local AT_ONCE = 8 -- meshes that are fetched at the same time
local TRIES = 4

local shelf = ServerStorage:FindFirstChild("Assets")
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
local BOX = Enum.CollisionFidelity.Box

-- Setting CollisionFidelity on a part whose mesh Studio hasn't fetched yet changes
-- the setting but leaves the shape of a box. So every mesh is made once with the
-- wanted shape and then put on all parts that use it.
local boxes = {}
local jobs = {}
local byKey = {}
local count = 0
for _, part in shelf:GetDescendants() do
	if part:IsA("MeshPart") then
		local model = part:FindFirstAncestorOfClass("Model")
		local shape = SHAPES[model and model:GetAttribute("Collide") or ""] or BOX
		if shape == BOX then
			if part.CollisionFidelity ~= BOX then
				table.insert(boxes, part)
				count += 1
			end
			continue
		end
		local key = `{part.MeshId} {shape.Name} {part.RenderFidelity.Name}`
		local job = byKey[key]
		if job == nil then
			job = { mesh = part.MeshId, shape = shape, detail = part.RenderFidelity, parts = {} }
			byKey[key] = job
			table.insert(jobs, job)
		end
		table.insert(job.parts, part)
		count += 1
	end
end

local failed = 0
local done = 0

local function finished(part: MeshPart, ok: boolean, problem: any)
	done += 1
	label.Text = `Please wait: {done} of {count}`
	if not ok then
		failed += 1
		warn(`GLPLACE {part:GetFullName()}: {problem}`)
	end
end

local function make(job): (boolean, any)
	local ok, made
	for try = 1, TRIES do
		ok, made = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromUri(job.mesh), {
				CollisionFidelity = job.shape,
				RenderFidelity = job.detail,
			})
		end)
		if ok then
			break
		end
		task.wait(2 ^ try)
	end
	return ok, made
end

for _, part in boxes do
	finished(
		part,
		pcall(function()
			part.CollisionFidelity = BOX
		end)
	)
end

local nextJob = 0
local working = AT_ONCE
for _ = 1, AT_ONCE do
	task.spawn(function()
		while nextJob < #jobs do
			nextJob += 1
			local job = jobs[nextJob]
			local ok, made = make(job)
			for _, part in job.parts do
				if not ok then
					finished(part, false, made)
					continue
				end
				finished(
					part,
					pcall(function()
						local size = part.Size
						part:ApplyMesh(made)
						part.Size = size
					end)
				)
			end
			if ok then
				made:Destroy()
			end
			task.wait()
		end
		working -= 1
	end)
end
while working > 0 do
	task.wait(0.1)
end

label.Text = if failed == 0
	then "Ready. Now: File > Publish to Roblox As"
	else `{failed} shapes didn't work. Please tell Claude before publishing.`
print(`GLPLACE done, {count} shapes from {#jobs} meshes, {failed} failed`)
