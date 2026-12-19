--!strict
-- Pure checks and maths for tools/prepare_gear.luau (offline gear prep, the
-- file-based twin of tools/studio_prepare_gear.luau). Plain number tables, no
-- Roblox types, so the Lune tests can run every rule directly.
--
-- Inputs come from rig.json (docs/art/gear-art-requests.md 1.4): metres in
-- Roblox axes (+X right, +Y up, +Z back), each mesh's box relative to its
-- body-part centre, `bodyCentres` = body-part centres in the scene. An import
-- is described per mesh by its Size and its position in the import Model's
-- pivot space (studs, any uniform import scale still applied) and whether it
-- is rotated relative to that pivot.

local GearArt = require("../src/shared/GearArt")

local GearPrep = {}

export type Vec = { number }
export type MeshEntry = { part: string, min: Vec, max: Vec, tris: number? }
export type Rig = {
	item: string,
	studM: number?,
	bodyCentres: { [string]: Vec },
	meshes: { [string]: MeshEntry },
}
-- One imported mesh: size and position (pivot space) in import studs.
export type Found = { size: Vec, pos: Vec, rotated: boolean }
export type Check = {
	ok: boolean,
	errors: { string },
	warnings: { string },
	names: { string }, -- rig meshes, sorted
	scale: number, -- import studs per rig stud
	orientation: string?, -- what the import looks like when it is not plain
}
export type Maps = { ColorMap: string, NormalMap: string, RoughnessMap: string, MetalnessMap: string }

-- Tolerances, studs (the studio script's): sizes per axis within 3% of the
-- box diagonal (at least 0.03), positions between meshes within 0.05.
GearPrep.SIZE_TOL = 0.03
GearPrep.SIZE_TOL_REL = 0.03
GearPrep.POS_TOL = 0.05

-- pbr.json key -> SurfaceAppearance property.
GearPrep.MAP_KEYS = table.freeze({
	{ "BaseColor", "ColorMap" },
	{ "Normal", "NormalMap" },
	{ "Roughness", "RoughnessMap" },
	{ "Metalness", "MetalnessMap" },
})

-- Roles whose BaseColor carries alpha (brief 1.5): AlphaMode = Transparency.
GearPrep.TRANSPARENT_ROLES = table.freeze({ Visor = true, Shield = true, Lens = true })

local function sub(a: Vec, b: Vec): Vec
	return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
end
local function add(a: Vec, b: Vec): Vec
	return { a[1] + b[1], a[2] + b[2], a[3] + b[3] }
end
local function mul(a: Vec, k: number): Vec
	return { a[1] * k, a[2] * k, a[3] * k }
end
local function len(a: Vec): number
	return math.sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3])
end
GearPrep.len = len

function GearPrep.fmt(v: Vec): string
	return string.format("%.3f, %.3f, %.3f", v[1], v[2], v[3])
end

function GearPrep.studM(rig: Rig): number
	return rig.studM or GearArt.STUD_M
end

-- Box size, studs.
function GearPrep.expectedSize(rig: Rig, e: MeshEntry): Vec
	return mul(sub(e.max, e.min), 1 / GearPrep.studM(rig))
end

-- Box centre relative to the body part, studs.
function GearPrep.expectedCentre(rig: Rig, e: MeshEntry): Vec
	return mul(add(e.max, e.min), 0.5 / GearPrep.studM(rig))
end

-- Box centre in the Blender scene layout, studs.
function GearPrep.scenePos(rig: Rig, e: MeshEntry): Vec
	return add(mul(rig.bodyCentres[e.part], 1 / GearPrep.studM(rig)), GearPrep.expectedCentre(rig, e))
end

-- PivotOffset position: the body-part centre seen from the mesh centre.
function GearPrep.pivotOffset(rig: Rig, e: MeshEntry): Vec
	return mul(GearPrep.expectedCentre(rig, e), -1)
end

-- The role after "<part>_" ("Head_Visor" -> "Visor").
function GearPrep.role(name: string): string
	local cut = string.find(name, "_", 1, true)
	return if cut ~= nil then string.sub(name, cut + 1) else ""
end

function GearPrep.isTransparent(name: string): boolean
	return GearPrep.TRANSPARENT_ROLES[GearPrep.role(name)] == true
end

local function isVec(v: any): boolean
	return type(v) == "table" and type(v[1]) == "number" and type(v[2]) == "number" and type(v[3]) == "number"
end

-- Problems with rig.json itself (empty list = usable).
function GearPrep.validateRig(rig: any): { string }
	local errors: { string } = {}
	if type(rig) ~= "table" then
		return { "rig.json is not an object" }
	end
	if type(rig.item) ~= "string" or rig.item == "" then
		table.insert(errors, "rig.json has no `item`")
	end
	if rig.studM ~= nil and (type(rig.studM) ~= "number" or rig.studM <= 0) then
		table.insert(errors, "rig.json `studM` must be a positive number")
	end
	if type(rig.meshes) ~= "table" or next(rig.meshes) == nil then
		table.insert(errors, "rig.json has no `meshes`")
		return errors
	end
	if type(rig.bodyCentres) ~= "table" then
		table.insert(errors, "rig.json has no `bodyCentres`")
		return errors
	end
	for name, e in rig.meshes do
		if type(e) ~= "table" or not isVec(e.min) or not isVec(e.max) then
			table.insert(errors, `{name}: needs min and max as [x, y, z]`)
			continue
		end
		if type(e.part) ~= "string" or not GearArt.isBodyPart(e.part) then
			table.insert(errors, `{name}: part {tostring(e.part)} is not an R15 body part`)
			continue
		end
		if not isVec(rig.bodyCentres[e.part]) then
			table.insert(errors, `{name}: no bodyCentres entry for {e.part}`)
		end
		for i = 1, 3 do
			if e.max[i] < e.min[i] then
				table.insert(errors, `{name}: max < min on axis {i}`)
				break
			end
		end
	end
	table.sort(errors)
	return errors
end

-- The 48 ways an import can map rig axes onto Roblox axes (axis swaps times
-- mirrors). got[i] = sign[i] * want[perm[i]]. Identity first.
type Mapping = { perm: { number }, sign: { number } }
local PERMS = { { 1, 2, 3 }, { 1, 3, 2 }, { 2, 1, 3 }, { 2, 3, 1 }, { 3, 1, 2 }, { 3, 2, 1 } }
local MAPPINGS: { Mapping } = {}
for _, perm in PERMS do
	for bits = 0, 7 do
		local sign = {
			if bits % 2 >= 1 then -1 else 1,
			if bits % 4 >= 2 then -1 else 1,
			if bits % 8 >= 4 then -1 else 1,
		}
		table.insert(MAPPINGS, { perm = perm, sign = sign })
	end
end

local AXES = { "X", "Y", "Z" }

-- A readable name for a mapping: "mirrored in Z", "turned 180 about Y",
-- or the axis map ("X = rig Z, Y = rig Y, Z = -rig X").
function GearPrep.describe(perm: { number }, sign: { number }): string
	local plain = perm[1] == 1 and perm[2] == 2 and perm[3] == 3
	if plain then
		local flipped: { string } = {}
		for i = 1, 3 do
			if sign[i] < 0 then
				table.insert(flipped, AXES[i])
			end
		end
		if #flipped == 0 then
			return "as rig.json"
		elseif #flipped == 1 then
			return `mirrored in {flipped[1]}`
		elseif #flipped == 2 then
			local about = if sign[1] > 0 then "X" elseif sign[2] > 0 then "Y" else "Z"
			return `turned 180 about {about}`
		end
		return "mirrored through the centre (X, Y and Z flipped)"
	end
	local parts: { string } = {}
	for i = 1, 3 do
		table.insert(parts, `{AXES[i]} = {if sign[i] < 0 then "-" else ""}rig {AXES[perm[i]]}`)
	end
	return `axes swapped ({table.concat(parts, ", ")})`
end

-- Worst misfit of an import against the rig under a mapping, as a ratio of
-- the tolerances (<= 1 fits). Sizes ignore signs.
local function misfit(
	names: { string },
	want: { [string]: { size: Vec, pos: Vec } },
	got: { [string]: { size: Vec, pos: Vec } },
	m: Mapping
): number
	local worst = 0
	for _, n in names do
		local w, g = want[n], got[n]
		local tol = math.max(GearPrep.SIZE_TOL, len(w.size) * GearPrep.SIZE_TOL_REL)
		local ws = { w.size[m.perm[1]], w.size[m.perm[2]], w.size[m.perm[3]] }
		local wp = {
			m.sign[1] * w.pos[m.perm[1]],
			m.sign[2] * w.pos[m.perm[2]],
			m.sign[3] * w.pos[m.perm[3]],
		}
		worst = math.max(worst, len(sub(g.size, ws)) / tol, len(sub(g.pos, wp)) / GearPrep.POS_TOL)
	end
	return worst
end

-- Check an import against rig.json. `found` holds every imported mesh whose
-- name is in rig.json; `extra` the names of other imported meshes (skipped).
function GearPrep.check(rig: Rig, found: { [string]: Found }, extra: { string }?): Check
	local errors: { string } = {}
	local warnings: { string } = {}
	local names: { string } = {}
	for name, e in rig.meshes do
		if found[name] == nil then
			table.insert(errors, `missing mesh {name}`)
		else
			table.insert(names, name)
		end
		local part = GearArt.attachPart(name, nil)
		if part ~= e.part then
			table.insert(
				warnings,
				`{name}: name does not start with {e.part}_ (the Attach attribute decides)`
			)
		end
	end
	for _, n in extra or {} do
		table.insert(warnings, `{n}: not in rig.json, skipped`)
	end
	table.sort(names)
	table.sort(errors)
	local result: Check = {
		ok = false,
		errors = errors,
		warnings = warnings,
		names = names,
		scale = 1,
		orientation = nil,
	}
	if #names == 0 then
		table.insert(errors, "no mesh of rig.json found in the import")
		return result
	end

	-- Uniform import scale: summed box diagonals (blind to axis swaps).
	local sumGot, sumWant = 0, 0
	for _, n in names do
		sumGot += len(found[n].size)
		sumWant += len(GearPrep.expectedSize(rig, rig.meshes[n]))
	end
	local k = if sumWant > 0 then sumGot / sumWant else 0
	if not (k > 1e-6 and k < 1e6) then
		table.insert(errors, `can't work out the import scale ({k})`)
		return result
	end
	result.scale = k

	for _, n in names do
		if found[n].rotated then
			table.insert(errors, `{n}: imported rotated; transforms were not applied`)
		end
	end

	-- Sizes and layout relative to the biggest mesh, in rig studs.
	local biggest = names[1]
	for _, n in names do
		if
			len(GearPrep.expectedSize(rig, rig.meshes[n]))
			> len(GearPrep.expectedSize(rig, rig.meshes[biggest]))
		then
			biggest = n
		end
	end
	local baseGot = found[biggest].pos
	local baseWant = GearPrep.scenePos(rig, rig.meshes[biggest])
	local want: { [string]: { size: Vec, pos: Vec } } = {}
	local got: { [string]: { size: Vec, pos: Vec } } = {}
	for _, n in names do
		local e = rig.meshes[n]
		want[n] = { size = GearPrep.expectedSize(rig, e), pos = sub(GearPrep.scenePos(rig, e), baseWant) }
		got[n] = { size = mul(found[n].size, 1 / k), pos = mul(sub(found[n].pos, baseGot), 1 / k) }
	end

	local identity = MAPPINGS[1]
	if misfit(names, want, got, identity) > 1 then
		for _, n in names do
			local w, g = want[n], got[n]
			local tol = math.max(GearPrep.SIZE_TOL, len(w.size) * GearPrep.SIZE_TOL_REL)
			if len(sub(g.size, w.size)) > tol then
				table.insert(
					errors,
					`{n}: size {GearPrep.fmt(g.size)} vs rig.json {GearPrep.fmt(w.size)}: axes or bbox wrong`
				)
			end
			if len(sub(g.pos, w.pos)) > GearPrep.POS_TOL then
				table.insert(
					errors,
					`{n}: at {GearPrep.fmt(g.pos)} from {biggest}, rig.json says {GearPrep.fmt(w.pos)}`
				)
			end
		end
		-- Name what the import looks like: the mappings that fit (a
		-- symmetric layout fits more than one; keep those with the fewest
		-- flips: a mapping is dropped when one with the same axes and only
		-- some of its flips fits too.
		local fitting: { Mapping } = {}
		for i = 2, #MAPPINGS do
			if misfit(names, want, got, MAPPINGS[i]) <= 1 then
				table.insert(fitting, MAPPINGS[i])
			end
		end
		local fits: { string } = {}
		for _, m in fitting do
			local reducible = false
			for _, other in fitting do
				local subset, fewer = true, false
				for i = 1, 3 do
					subset = subset and other.perm[i] == m.perm[i] and (other.sign[i] > 0 or m.sign[i] < 0)
					fewer = fewer or (other.sign[i] > 0 and m.sign[i] < 0)
				end
				reducible = reducible or (subset and fewer)
			end
			if not reducible then
				table.insert(fits, GearPrep.describe(m.perm, m.sign))
			end
		end
		if #fits > 0 then
			result.orientation = table.concat(fits, " or ")
			table.insert(errors, `the import looks {result.orientation}: check the FBX export axes`)
		end
		if #errors == 0 then
			table.insert(errors, "import does not match rig.json")
		end
	else
		-- Mirror-symmetric layouts hide a mirror: say so.
		local mirrorX = MAPPINGS[2]
		if misfit(names, want, got, mirrorX) <= 1 then
			table.insert(
				warnings,
				"layout is symmetric in X, so a left/right mirror can't be seen: check sides by eye"
			)
		end
	end
	result.ok = #errors == 0
	return result
end

-- Normalise an uploaded id ("rbxassetid://N", N, "N", or upload-images.py's
-- {assetId = "N"}) to "rbxassetid://N"; nil when unusable.
function GearPrep.assetUri(v: any): string?
	if type(v) == "table" then
		v = v.assetId
	end
	if type(v) == "number" then
		return `rbxassetid://{string.format("%d", v)}`
	end
	if type(v) ~= "string" then
		return nil
	end
	if string.match(v, "^%d+$") then
		return `rbxassetid://{v}`
	end
	if string.match(v, "^rbxassetid://%d+$") then
		return v
	end
	return nil
end

local function normPath(p: string): string
	p = string.gsub(p, "\\", "/")
	p = string.gsub(p, "^%./", "")
	return p
end

-- File name without folders and extension ("textures_pbr/a_Normal.png" -> "a_Normal").
local function stem(p: string): string
	local file = string.match(p, "([^/]+)$") or p
	return string.match(file, "^(.*)%.[^.]*$") or file
end

-- Look an uploaded map up: by its pbr.json path, else by file name stem (the
-- key tools/upload-images.py writes).
function GearPrep.lookupId(ids: { [string]: any }, path: string): string?
	local direct = ids[path]
	if direct ~= nil then
		return GearPrep.assetUri(direct)
	end
	local want = normPath(path)
	for key, v in ids do
		if normPath(key) == want then
			return GearPrep.assetUri(v)
		end
	end
	local s = stem(want)
	if ids[s] ~= nil then
		return GearPrep.assetUri(ids[s])
	end
	return nil
end

-- SurfaceAppearance maps per rig mesh. Returns the maps and a sorted list of
-- what is missing (pbr.json entries, or uploads by png path).
function GearPrep.textures(
	names: { string },
	pbr: { [string]: any },
	ids: { [string]: any }
): ({ [string]: Maps }, { string })
	local maps: { [string]: Maps } = {}
	local missing: { [string]: boolean } = {}
	for _, n in names do
		local entry = pbr[n]
		if type(entry) ~= "table" then
			missing[`{n}: no pbr.json entry`] = true
			continue
		end
		local m: { [string]: string } = {}
		for _, pair in GearPrep.MAP_KEYS do
			local path = entry[pair[1]]
			if type(path) ~= "string" then
				missing[`{n}: no {pair[1]} in pbr.json`] = true
				continue
			end
			local uri = GearPrep.lookupId(ids, path)
			if uri == nil then
				missing[path] = true
			else
				m[pair[2]] = uri
			end
		end
		if m.ColorMap and m.NormalMap and m.RoughnessMap and m.MetalnessMap then
			maps[n] = {
				ColorMap = m.ColorMap,
				NormalMap = m.NormalMap,
				RoughnessMap = m.RoughnessMap,
				MetalnessMap = m.MetalnessMap,
			}
		end
	end
	local list: { string } = {}
	for k in missing do
		table.insert(list, k)
	end
	table.sort(list)
	return maps, list
end

return table.freeze(GearPrep)
