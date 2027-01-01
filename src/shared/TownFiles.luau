--!strict
-- The list of files the town is made of, for the hideout: there they are fetched
-- while somebody looks through their gear, so the raid doesn't have to wait for
-- them (client/TownAhead). tools/upload/town_files.luau writes it into the place.
--
-- A line is one letter and a number: m is a mesh, p a picture.
local TownFiles = {}

TownFiles.NAME = "TownFiles" -- a folder in ReplicatedStorage
TownFiles.LOOKS = "Looks" -- in it: one small piece with each of the town's surfaces
TownFiles.ROOM = 190000 -- letters one StringValue holds at most, with some to spare

export type File = { kind: string, id: string }
-- `gap` is how far it is from a start, in studs, and there is one for each start.
export type Seen = { file: File, gaps: { number } }

local RINGS = { 45, 110, 200 } -- studs; the first is what client/Curtain waits for

-- What stands around the starts comes first, and there what most of them need:
-- nobody knows yet where they will begin.
function TownFiles.order(all: { Seen }): { File }
	local ranks: { [Seen]: number } = {}
	for i, seen in all do
		local ring, needed = #RINGS + 1, 0
		for _, gap in seen.gaps do
			for r, reach in RINGS do
				if gap < reach then
					if r < ring then
						ring, needed = r, 0
					end
					needed += if r == ring then 1 else 0
					break
				end
			end
		end
		ranks[seen] = ring * 1e9 - needed * 1e6 + i -- the last one keeps the order the same every time
	end
	local sorted = table.clone(all)
	table.sort(sorted, function(a: Seen, b: Seen): boolean
		return ranks[a] < ranks[b]
	end)
	local files: { File } = {}
	for _, seen in sorted do
		table.insert(files, seen.file)
	end
	return files
end

function TownFiles.write(files: { File }): { string }
	local texts: { string }, lines: { string }, long = {}, {}, 0
	for _, file in files do
		local line = file.kind .. file.id
		if long + #line + 1 > TownFiles.ROOM then
			table.insert(texts, table.concat(lines, "\n"))
			lines, long = {}, 0
		end
		table.insert(lines, line)
		long += #line + 1
	end
	table.insert(texts, table.concat(lines, "\n"))
	return texts
end

function TownFiles.read(text: string): { File }
	local files: { File } = {}
	for kind, id in string.gmatch(text, "([mp])(%d+)") :: any do
		table.insert(files, { kind = kind, id = id })
	end
	return files
end

return TownFiles
