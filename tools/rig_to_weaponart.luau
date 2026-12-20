--!strict
-- Converts Codex rig.json files into WeaponArt.luau rig entries.
--
--   lune run tools/rig_to_weaponart <source>... [--write]
--
-- <source> is one of:
--   art/weapons/<id>/rig.json                  a file on disk
--   <git ref>:art/<kind>/<id>/rig.json         a file on a branch, e.g.
--                                              origin/art/guns-detail:art/weapons/vk74_stray/rig.json
--   <git ref>:<kind>                           every <id> under art/<kind>/ on that ref
--                                              (kind = weapons, mods or mags)
--
-- The item id is the rig.json's folder name and the kind its parent folder:
-- weapons -> `rigs`, mods -> `modRigs`, mags -> `magRigs` in
-- src/shared/WeaponArt.luau. Numbers are rounded to 0.1 mm; points are ordered
-- like the hand-written entries (sights, muzzle, grips, trigger, Mount_*,
-- MagWell, Port), groups keep the rig.json order. A weapon group whose slot
-- path names no root slot of that gun (Weapons.luau) is dropped with a
-- warning: the piece stays fixed on the model (e.g. the DU-45 has no
-- handguard slot). "irons" and "muzzleDevice" are always kept.
--
-- Without --write the entries are printed. With --write each entry replaces
-- the item's entry in WeaponArt.luau (or is appended to its table); the
-- output is already stylua-formatted.
-- Warnings (points outside the box, missing required points) go to stderr.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local Weapons = require("../src/shared/Weapons")

local WEAPON_ART = "src/shared/WeaponArt.luau"

local TABLES: { [string]: string } = {
	weapons = "rigs",
	mods = "modRigs",
	mags = "magRigs",
}

-- Points listed first, in this order; then Mount_* and the tail, then the rest.
local HEAD = {
	"Mount",
	"RearAperture",
	"FrontPost",
	"EyeRear",
	"EyeFront",
	"Muzzle",
	"PistolGrip",
	"Handguard",
	"LeftGrip",
	"Trigger",
	"Light",
	"Laser",
}
local TAIL = { "MagWell", "Port" }

local REQUIRED: { [string]: { string } } = {
	weapons = { "Muzzle", "PistolGrip", "Handguard", "Trigger" },
	mods = { "Mount" },
	mags = { "Mount" },
}

local function warnLine(msg: string)
	stdio.ewrite(`warning: {msg}\n`)
end

local function fail(msg: string): never
	stdio.ewrite(`error: {msg}\n`)
	process.exit(1)
	error(msg)
end

local function git(args: { string }): string
	local r = process.exec("git", args)
	if not r.ok then
		fail(`git {table.concat(args, " ")}: {r.stderr}`)
	end
	return r.stdout
end

local function num(v: number): string
	local s = string.format("%.4f", v)
	s = string.gsub(s, "0+$", "")
	s = string.gsub(s, "%.$", "")
	if s == "-0" then
		s = "0"
	end
	return s
end

local function vec(v: { number }): string
	return `\{ {num(v[1])}, {num(v[2])}, {num(v[3])} \}`
end

local function isIdent(key: string): boolean
	return string.match(key, "^[%a_][%w_]*$") ~= nil
end

local function keyText(key: string): string
	return if isIdent(key) then key else `["{key}"]`
end

-- Keys of the JSON object `section` in the order they appear in `raw`.
local function keyOrder(raw: string, section: string, keys: { string }): { string }
	local start = string.find(raw, `"{section}"%s*:`) or 1
	local pos: { [string]: number } = {}
	for _, k in keys do
		pos[k] = string.find(raw, `"{k}"`, start, true) or math.huge
	end
	table.sort(keys, function(a: string, b: string): boolean
		if pos[a] ~= pos[b] then
			return pos[a] < pos[b]
		end
		return a < b
	end)
	return keys
end

type RigJson = {
	bboxMin: { number }?,
	bboxMax: { number }?,
	bbox_min: { number }?,
	bbox_max: { number }?,
	points: { [string]: { number } }?,
	groups: { [string]: string }?,
}

-- The Luau entry text (one tab deep, as inside the rigs table).
local function entry(id: string, kind: string, raw: string): string
	local rig = serde.decode("json", raw) :: RigJson
	local bmin = rig.bboxMin or rig.bbox_min
	local bmax = rig.bboxMax or rig.bbox_max
	if bmin == nil or bmax == nil then
		fail(`{id}: rig.json has no bboxMin/bboxMax`)
	end
	local points = rig.points or {}
	local lines = {
		`\t{keyText(id)} = \{`,
		`\t\tbboxMin = {vec(bmin :: { number })},`,
		`\t\tbboxMax = {vec(bmax :: { number })},`,
		"\t\tpoints = {",
	}
	local done: { [string]: boolean } = {}
	local ordered: { string } = {}
	for _, k in HEAD do
		if points[k] ~= nil then
			table.insert(ordered, k)
			done[k] = true
		end
	end
	local mounts: { string } = {}
	local rest: { string } = {}
	for k in points do
		if not done[k] and not table.find(TAIL, k) then
			table.insert(if string.match(k, "^Mount_") then mounts else rest, k)
		end
	end
	for _, k in keyOrder(raw, "points", mounts) do
		table.insert(ordered, k)
	end
	for _, k in TAIL do
		if points[k] ~= nil then
			table.insert(ordered, k)
		end
	end
	for _, k in keyOrder(raw, "points", rest) do
		table.insert(ordered, k)
	end
	for _, k in ordered do
		local p = points[k]
		table.insert(lines, `\t\t\t{keyText(k)} = {vec(p)},`)
		for axis = 1, 3 do
			local lo, hi = (bmin :: { number })[axis], (bmax :: { number })[axis]
			if p[axis] < lo - 1e-4 or p[axis] > hi + 1e-4 then
				warnLine(`{id}: point {k} axis {axis} ({p[axis]}) is outside the box [{lo}, {hi}]`)
			end
		end
	end
	for _, k in REQUIRED[kind] or {} do
		if points[k] == nil then
			warnLine(`{id}: missing point {k}`)
		end
	end
	table.insert(lines, "\t\t},")
	local groups = rig.groups or {}
	local slotNames: { [string]: boolean }? = nil
	if kind == "weapons" then
		local stats = Weapons.get(id)
		if stats == nil then
			warnLine(`{id}: not in Weapons.luau, groups are not checked`)
		else
			local names: { [string]: boolean } = {}
			for _, slot in stats.slots do
				names[slot.name] = true
			end
			slotNames = names
		end
	end
	local groupKeys: { string } = {}
	for k, path in groups do
		local top = string.split(path, "/")[1]
		if slotNames ~= nil and path ~= "irons" and path ~= "muzzleDevice" and not slotNames[top] then
			warnLine(`{id}: group {k} -> {path} names no slot of the gun, dropped (piece stays fixed)`)
		else
			table.insert(groupKeys, k)
		end
	end
	if #groupKeys > 0 then
		table.insert(lines, "\t\tgroups = {")
		for _, k in keyOrder(raw, "groups", groupKeys) do
			table.insert(lines, `\t\t\t{keyText(k)} = "{groups[k]}",`)
		end
		table.insert(lines, "\t\t},")
	end
	table.insert(lines, "\t},")
	return table.concat(lines, "\n")
end

type Source = { id: string, kind: string, raw: string }

local function fromPath(path: string, raw: string): Source
	local kind, id = string.match(path, "([%w_]+)[/\\]([%w_]+)[/\\]rig%.json$")
	if kind == nil or id == nil or TABLES[kind] == nil then
		fail(`{path}: expected .../(weapons|mods|mags)/<id>/rig.json`)
	end
	return { id = id :: string, kind = kind :: string, raw = raw }
end

local function collect(arg: string): { Source }
	if fs.isFile(arg) then
		return { fromPath(arg, fs.readFile(arg)) }
	end
	local ref, path = string.match(arg, "^(.-):(.+)$")
	if ref == nil or path == nil then
		fail(`{arg}: not a file and not <ref>:<path>`)
	end
	if TABLES[path :: string] ~= nil then
		local out: { Source } = {}
		local listing = git({ "ls-tree", "-r", "--name-only", ref :: string, `art/{path}/` })
		for line in string.gmatch(listing, "[^\n]+") do
			if string.match(line, "/rig%.json$") then
				table.insert(out, fromPath(line, git({ "show", `{ref}:{line}` })))
			end
		end
		return out
	end
	return { fromPath(path :: string, git({ "show", arg })) }
end

-- Replaces (or appends) `id`'s entry in table `tableName` of `src`.
local function upsert(src: string, tableName: string, id: string, text: string): string
	local header = `\nlocal {tableName}: \{ [string]: Rig \} = \{\n`
	local hs, he = string.find(src, header, 1, true)
	if hs == nil or he == nil then
		fail(`{WEAPON_ART}: no table "local {tableName}: \{ [string]: Rig \} = \{"`)
	end
	local close = string.find(src, "\n}\n", he, true)
	if close == nil then
		fail(`{WEAPON_ART}: table {tableName} has no closing brace`)
	end
	local body = string.sub(src, (he :: number) + 1, close :: number)
	local open = `\t{keyText(id)} = \{\n`
	local es = string.find(body, open, 1, true)
	if es ~= nil and (es == 1 or string.sub(body, es - 1, es - 1) == "\n") then
		local ee = string.find(body, "\n\t},\n", es, true)
		if ee == nil then
			fail(`{WEAPON_ART}: entry {id} is not closed`)
		end
		body = string.sub(body, 1, es - 1) .. text .. string.sub(body, (ee :: number) + 4)
	else
		body = body .. text .. "\n"
	end
	return string.sub(src, 1, he :: number) .. body .. string.sub(src, (close :: number) + 1)
end

local args = process.args
local write = false
local sources: { Source } = {}
for _, a in args do
	if a == "--write" then
		write = true
	else
		for _, s in collect(a) do
			table.insert(sources, s)
		end
	end
end
if #sources == 0 then
	print("usage: lune run tools/rig_to_weaponart <rig.json | ref:path | ref:kind>... [--write]")
	process.exit(1)
end

local src = if write then fs.readFile(WEAPON_ART) else ""
for _, s in sources do
	local text = entry(s.id, s.kind, s.raw)
	if write then
		src = upsert(src, TABLES[s.kind], s.id, text)
		print(`{TABLES[s.kind]}.{s.id}`)
	else
		print(`-- {s.kind}/{s.id} -> {TABLES[s.kind]}`)
		print(text)
	end
end
if write then
	fs.writeFile(WEAPON_ART, src)
end
