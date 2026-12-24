--!nocheck
-- Runs in Studio as a temporary local plugin, never in the game. Roblox turns an
-- uploaded FBX into a Model but tells only the Model's id. This loads each Model
-- and writes one line per mesh into Studio's log. Nothing is saved or changed.
--
-- tools/upload/ids.py writes a copy with the ids in and reads the log again.

local MODELS = {} --[[MODELS]]

local HttpService = game:GetService("HttpService")

local LONGEST = 750 -- characters of meshes in one line

local waiting = {}
for key, asset in MODELS do
	table.insert(waiting, { key = key, asset = asset })
end

local function say(row)
	print(`GLMESH {HttpService:JSONEncode(row)}`)
end

local function read(key: string, asset: number)
	local roots, problem
	for attempt = 1, 4 do
		local ok, found = pcall(game.GetObjects, game, `rbxassetid://{asset}`)
		if ok then
			roots = found
			break
		end
		problem = tostring(found)
		task.wait(2 ^ attempt)
	end
	if roots == nil then
		say({ key = key, asset = asset, problem = problem })
		return
	end
	local meshes = {}
	for _, root in roots do
		local all = root:GetDescendants()
		table.insert(all, root)
		for _, part in all do
			if part:IsA("MeshPart") then
				local size, turn = part.MeshSize, { part.CFrame:ToOrientation() }
				table.insert(meshes, {
					name = part.Name,
					mesh = part.MeshId,
					size = { size.X, size.Y, size.Z },
					turn = turn,
				})
			end
		end
		root:Destroy()
	end
	-- Studio cuts a line of its log off after 1,024 characters, so a model with
	-- many meshes is told in pieces.
	local pieces = { {} }
	for _, mesh in meshes do
		local piece = pieces[#pieces]
		table.insert(piece, mesh)
		if #piece > 1 and #HttpService:JSONEncode(piece) > LONGEST then
			table.remove(piece)
			table.insert(pieces, { mesh })
		end
	end
	for i, piece in pieces do
		say({ key = key, asset = asset, meshes = piece, piece = i, of = #pieces })
	end
end

local running = 0
for _ = 1, 8 do
	running += 1
	task.spawn(function()
		while #waiting > 0 do
			local next = table.remove(waiting)
			read(next.key, next.asset)
		end
		running -= 1
	end)
end
repeat
	task.wait(0.5)
until running == 0
print("GLMESH done")
