--!strict
-- Guns with parts on them for the previews. The game draws these from the real
-- models (client/GunPicture); here compose.py makes pictures of them. A gun that
-- has none yet leaves a plan for it in <icons>/built, so after a preview:
--
--     python tools/preview/compose.py <claude-items> <icons>/built <ids.txt ...>
--
-- and the same preview once more.
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Gunsmith = harness.shared("Gunsmith")
local Shown = harness.shared("Inventory/Shown")
local Written = harness.shared("Gunsmith/Written")

local function numbers(frame: any): { number }
	return { frame:GetComponents() }
end

-- The picture of this gun (Inventory/Shown) in the folder with icons, or nil.
return function(text: string, icons: string): string?
	local gun = Written.read(text)
	local name = `built/{gun.id}-{string.sub(serde.hash("sha256", text), 1, 12)}`
	if fs.isFile(`{icons}/{name}.png`) then
		return name
	end
	local own, parts = {}, {}
	local layout = Gunsmith.layout(gun)
	for mesh, frame in layout.own do
		own[mesh] = if frame then numbers(frame) else false
	end
	local magazine = not Shown.empty(gun)
	for _, part in layout.parts do
		local without = {}
		for mesh in part.without do
			table.insert(without, mesh)
		end
		table.insert(parts, {
			id = part.id,
			frame = numbers(part.frame),
			without = without,
			stretch = part.stretch,
		})
		magazine = magazine and part.kind ~= "magazine"
	end
	if not magazine then
		own.Magazine = false
	end
	if not fs.isDir(`{icons}/built`) then
		fs.writeDir(`{icons}/built`)
	end
	fs.writeFile(
		`{icons}/{name}.json`,
		serde.encode("json", { text = text, gun = gun.id, own = own, parts = parts })
	)
	return nil
end
