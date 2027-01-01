--!strict
-- Fetches the town while somebody is still in the hideout. Roblox keeps on the
-- disk what it fetched once, so the raid finds it there. It is a few files at a
-- time and always the last in the row: the pages of the menu come first. Who
-- goes into a raid early fetches the rest there, as before.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Own = require("./Own")
local TownFiles = require(ReplicatedStorage.Shared.TownFiles)

local TownAhead = {}

local AFTER = 4 -- seconds after the loading screen: the first page gets its pictures
local AT_ONCE = 12 -- files
local BUSY = 8 -- files others wait for; with more of them this waits
local LOOK = 0.25 -- seconds between looks
local PATIENT = 20 -- looks; the number never gets small on some computers
local PAUSE = 0.05

local LOOKS = 9 -- surfaces that are drawn at once
local SHOWN = 1.5 -- seconds
local SIZE = 64 -- pixels for all of them
local CLEAR = 0.99 -- what is all the way clear isn't drawn, and so not fetched

-- An instance that has the file: PreloadAsync knows from it what kind it is.
local function holder(file: TownFiles.File): Instance
	local id = `rbxassetid://{file.id}`
	if file.kind == "m" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.FileMesh
		mesh.MeshId = id
		return mesh
	end
	local picture = Instance.new("Decal")
	picture.Texture = id
	return picture
end

local function wait()
	for _ = 1, PATIENT do
		if ContentProvider.RequestQueueSize <= BUSY then
			break
		end
		task.wait(LOOK)
	end
end

local function files(list: { TownFiles.File })
	for i = 1, #list, AT_ONCE do
		wait()
		local lot: { Instance } = {}
		for k = i, math.min(i + AT_ONCE - 1, #list) do
			table.insert(lot, holder(list[k]))
		end
		ContentProvider:PreloadAsync(lot) -- goes on after what it can't get
		for _, thing in lot do
			thing:Destroy()
		end
		task.wait(PAUSE)
	end
end

-- PreloadAsync does nothing for a SurfaceAppearance: those only come when they are
-- drawn. So a few at a time stand in a corner, too clear to be seen.
local function looks(pieces: { Instance })
	local gui = Own.screen("TownAhead", -20)
	local frame = Instance.new("ViewportFrame")
	frame.BackgroundTransparency = 1
	frame.ImageTransparency = CLEAR
	frame.Size = UDim2.fromOffset(SIZE, SIZE)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.new(0, 0, 7)
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Parent = gui
	for i = 1, #pieces, LOOKS do
		local shown: { Instance } = {}
		for k = i, math.min(i + LOOKS - 1, #pieces) do
			local piece = pieces[k]:Clone()
			if piece:IsA("BasePart") then
				piece.CFrame = CFrame.new((k - i) % 3 - 1, (k - i) // 3 - 1, 0)
				piece.Parent = frame
				table.insert(shown, piece)
			end
		end
		task.wait(SHOWN)
		for _, piece in shown do
			piece:Destroy()
		end
	end
	gui:Destroy()
end

function TownAhead.start()
	local folder = ReplicatedStorage:FindFirstChild(TownFiles.NAME)
	if folder == nil then
		return -- a copy with files of its own has nothing to fetch
	end
	task.spawn(function()
		while ReplicatedFirst:GetAttribute("Ready") ~= true do
			task.wait(LOOK)
		end
		task.wait(AFTER)
		local all: { TownFiles.File } = {}
		for i = 1, #folder:GetChildren() do
			local text = folder:FindFirstChild(tostring(i))
			if text and text:IsA("StringValue") then
				for _, file in TownFiles.read(text.Value) do
					table.insert(all, file)
				end
			end
		end
		local surfaces = folder:FindFirstChild(TownFiles.LOOKS)
		if surfaces then
			looks(surfaces:GetChildren()) -- there are few, and every wall needs one
		end
		files(all)
		ReplicatedFirst:SetAttribute("TownHere", true) -- for the notes of the test place
	end)
end

return TownAhead
