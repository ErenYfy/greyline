--!strict
-- Offline gear prep (tools/prepare_gear.luau): import checks against
-- rig.json, scale undo, pivots, textures, and the written Model, on synthetic
-- imports built in memory from Codex's helmet rig.json files
-- (tests/fixtures/gear, copied from origin/art/gear3d).
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local GearPrep = require("../tools/GearPrep")
local GearPrepModel = require("../tools/GearPrepModel")
local T = require("./TestKit")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3

local FIXTURES = "tests/fixtures/gear"
local HELMETS = { "helmet_hc1", "helmet_cap", "helmet_ballistic", "helmet_bulwark", "helmet_arc3" }

local function rigOf(id: string): GearPrep.Rig
	return serde.decode("json", fs.readFile(`{FIXTURES}/{id}.rig.json`))
end

local function near(a: number, b: number, label: string, eps: number?)
	if math.abs(a - b) > (eps or 1e-4) then
		error(`{label}: expected {b}, got {a}`, 2)
	end
end

local function nearV(a: any, b: { number }, label: string, eps: number?)
	near(a.X, b[1], `{label} X`, eps)
	near(a.Y, b[2], `{label} Y`, eps)
	near(a.Z, b[3], `{label} Z`, eps)
end

local function hasLine(list: { string }, needle: string): boolean
	for _, l in list do
		if string.find(l, needle, 1, true) then
			return true
		end
	end
	return false
end

type ImportOpts = {
	scale: number?, -- uniform import scale
	perm: { number }?, -- import axis i shows rig axis perm[i]
	sign: { number }?, -- and is flipped when -1
	pivot: any?, -- the import Model's WorldPivot
	nest: boolean?, -- meshes inside a sub-Model / Folder / another mesh
	rotate: string?, -- this mesh imported rotated
	extra: boolean?, -- an extra mesh not in rig.json
	drop: string?, -- this mesh missing
}

-- A raw Studio import of `rig` as Studio would save it: a Model named after
-- the item, MeshParts at their scene layout in the Model's pivot space.
local function import(rig: GearPrep.Rig, opts: ImportOpts?): any
	local o: ImportOpts = opts or {}
	local k = o.scale or 1
	local perm = o.perm or { 1, 2, 3 }
	local sign = o.sign or { 1, 1, 1 }
	local pivot = o.pivot or CFrame.new(12, 3.5, -7)
	local model = Instance.new("Model")
	model.Name = rig.item;
	(model :: any).WorldPivotData = pivot
	local holder = model
	if o.nest then
		local sub = Instance.new("Model")
		sub.Name = "Imported"
		sub.Parent = model
		local folder = Instance.new("Folder")
		folder.Name = "Meshes"
		folder.Parent = sub
		holder = folder
	end
	local names: { string } = {}
	for n in rig.meshes do
		table.insert(names, n)
	end
	table.sort(names)
	local first: any = nil
	for _, n in names do
		if n == o.drop then
			continue
		end
		local e = rig.meshes[n]
		local s = GearPrep.expectedSize(rig, e)
		local p = GearPrep.scenePos(rig, e)
		local part = Instance.new("MeshPart") :: any
		part.Name = n
		part.Size = Vector3.new(s[perm[1]], s[perm[2]], s[perm[3]]) * k
		local local3 = Vector3.new(sign[1] * p[perm[1]], sign[2] * p[perm[2]], sign[3] * p[perm[3]]) * k
		local cf = pivot * CFrame.new(local3)
		if n == o.rotate then
			cf = cf * CFrame.Angles(0, math.rad(90), 0)
		end
		part.CFrame = cf
		part.Anchored = true
		part.CanCollide = true
		-- What a textured import may carry already.
		local sa = Instance.new("SurfaceAppearance") :: any
		sa.ColorMap = "rbxassetid://1"
		sa.Parent = part
		if o.nest and first ~= nil then
			part.Parent = first -- Studio nests child meshes under their parent
		else
			part.Parent = holder
		end
		first = first or part
	end
	if o.extra then
		local junk = Instance.new("MeshPart") :: any
		junk.Name = "Cube.001"
		junk.Parent = first or holder
	end
	return model
end

local function idsFor(pbr: { [string]: any }): { [string]: string }
	local ids: { [string]: string } = {}
	local n = 1000
	local keys: { string } = {}
	for _, entry in pbr do
		for _, path in entry do
			if ids[path] == nil then
				ids[path] = "?"
				table.insert(keys, path)
			end
		end
	end
	table.sort(keys)
	for _, path in keys do
		n += 1
		ids[path] = `rbxassetid://{n}`
	end
	return ids
end

local function partsOf(model: any): { [string]: any }
	local out = {}
	for _, c in model:GetChildren() do
		out[c.Name] = c
	end
	return out
end

-- The prepared Model is what GearLook expects (sizes, pivots, flags).
local function assertPrepared(rig: GearPrep.Rig, model: any, pivot: any)
	T.eq(model.ClassName, "Model", "root class")
	T.eq(model.Name, rig.item, "root name")
	local parts = partsOf(model)
	local count = 0
	for n, e in rig.meshes do
		count += 1
		local p = parts[n]
		T.truthy(p ~= nil, `{n} in the Model`)
		T.eq(p.ClassName, "MeshPart", `{n} class`)
		T.eq(p.Parent, model, `{n} directly under the Model`)
		nearV(p.Size, GearPrep.expectedSize(rig, e), `{n} size`)
		local c = GearPrep.expectedCentre(rig, e)
		nearV(p.PivotOffset.Position, { -c[1], -c[2], -c[3] }, `{n} pivot`)
		local sp = GearPrep.scenePos(rig, e)
		local want = (pivot * CFrame.new(sp[1], sp[2], sp[3])).Position
		nearV(p.CFrame.Position, { want.X, want.Y, want.Z }, `{n} position`)
		-- PivotTo(body) lands the mesh centre at the part centre + its box centre.
		local body = (p.CFrame * p.PivotOffset).Position
		nearV(p.CFrame:PointToObjectSpace(body), { -c[1], -c[2], -c[3] }, `{n} body from mesh`)
		T.eq(p:GetAttribute("Attach"), e.part, `{n} Attach`)
		T.eq(p.Anchored, false, `{n} Anchored`)
		T.eq(p.CanCollide, false, `{n} CanCollide`)
		T.eq(p.CanQuery, false, `{n} CanQuery`)
		T.eq(p.CanTouch, false, `{n} CanTouch`)
		T.eq(p.Massless, true, `{n} Massless`)
		T.eq(p.CastShadow, true, `{n} CastShadow`)
		for _, ch in p:GetChildren() do
			T.falsy(ch:IsA("BasePart"), `{n} has no nested meshes`)
		end
	end
	T.eq(#model:GetChildren(), count, "only rig meshes in the Model")
end

-- Shoulder pad + front plate: not symmetric in X, Y or Z.
local function padsRig(): GearPrep.Rig
	return {
		item = "test_pads",
		studM = 0.28,
		bodyCentres = { UpperTorso = { 0, 0, 0 }, LeftUpperArm = { -0.42, 0.056, 0 } },
		meshes = {
			UpperTorso_Front = { part = "UpperTorso", min = { -0.2, -0.2, -0.2 }, max = { 0.2, 0.2, -0.1 } },
			LeftUpperArm_Guard = {
				part = "LeftUpperArm",
				min = { -0.16, 0, -0.15 },
				max = { 0.1, 0.2, 0.15 },
			},
		},
	}
end

return {
	{
		name = "every Codex helmet rig.json is usable and a plain import passes",
		run = function()
			for _, id in HELMETS do
				local rig = rigOf(id)
				T.eq(#GearPrep.validateRig(rig), 0, `{id} rig errors`)
				local src = import(rig)
				local r = GearPrepModel.prepare(src, rig, nil)
				T.truthy(r.ok, `{id}: {table.concat(r.errors, "; ")}`)
				near(r.check and r.check.scale or 0, 1, `{id} scale`)
				assertPrepared(rig, r.model, CFrame.new(12, 3.5, -7))
			end
		end,
	},
	{
		name = "box maths: studs from metres, centre and pivot from rig.json",
		run = function()
			local rig = rigOf("helmet_hc1")
			local shell = rig.meshes.Head_Shell
			local s = GearPrep.expectedSize(rig, shell)
			near(s[1], 0.41 / 0.28, "shell width")
			near(s[2], (0.244 + 0.084) / 0.28, "shell height", 1e-3)
			local c = GearPrep.expectedCentre(rig, shell)
			near(c[1], 0, "centre x")
			near(c[2], (0.244 - 0.084) / 2 / 0.28, "centre y", 1e-3)
			local p = GearPrep.scenePos(rig, shell)
			near(p[2], 1.4 + c[2], "scene y (head at 1.4 studs)", 1e-3)
			local pv = GearPrep.pivotOffset(rig, shell)
			near(pv[2], -c[2], "pivot y")
		end,
	},
	{
		name = "a uniformly scaled import is sized back to rig.json",
		run = function()
			local rig = rigOf("helmet_hc1")
			for _, k in { 0.01, 0.5, 3.57, 100 } do
				local r = GearPrepModel.prepare(import(rig, { scale = k }), rig, nil)
				T.truthy(r.ok, `scale {k}: {table.concat(r.errors, "; ")}`)
				near(r.check and r.check.scale or 0, k, `scale {k}`, k * 1e-3)
				assertPrepared(rig, r.model, CFrame.new(12, 3.5, -7))
			end
		end,
	},
	{
		name = "a mirrored import (front/back) is refused and named",
		run = function()
			local rig = rigOf("helmet_hc1")
			local r = GearPrepModel.prepare(import(rig, { sign = { 1, 1, -1 }, scale = 2 }), rig, nil)
			T.falsy(r.ok, "mirrored Z refused")
			T.eq(r.model, nil, "no model")
			T.eq(r.check and r.check.orientation, "mirrored in Z", "orientation")
			T.truthy(hasLine(r.errors, "Head_Rails: at"), "names the misplaced mesh")
		end,
	},
	{
		name = "a left/right mirror is caught when the layout is not symmetric",
		run = function()
			local rig = padsRig()
			T.eq(#GearPrep.validateRig(rig), 0, "rig ok")
			local ok = GearPrepModel.prepare(import(rig), rig, nil)
			T.truthy(ok.ok, table.concat(ok.errors, "; "))
			T.falsy(hasLine(ok.warnings, "symmetric in X"), "no symmetry warning")
			local r = GearPrepModel.prepare(import(rig, { sign = { -1, 1, 1 } }), rig, nil)
			T.falsy(r.ok, "mirrored X refused")
			T.eq(r.check and r.check.orientation, "mirrored in X", "orientation")
		end,
	},
	{
		name = "X-symmetric helmets pass with a warning that a mirror can't be seen",
		run = function()
			local rig = rigOf("helmet_hc1")
			local r = GearPrepModel.prepare(import(rig), rig, nil)
			T.truthy(hasLine(r.warnings, "symmetric in X"), "symmetry warning")
		end,
	},
	{
		name = "turned and axis-swapped imports are refused with a hint",
		run = function()
			local pads = padsRig()
			local turned = GearPrepModel.prepare(import(pads, { sign = { -1, 1, -1 } }), pads, nil)
			T.falsy(turned.ok, "turned refused")
			T.eq(turned.check and turned.check.orientation, "turned 180 about Y", "turned")
			-- Bulwark is symmetric in X: a turn looks like a mirror in Z.
			local rig = rigOf("helmet_bulwark")
			local both = GearPrepModel.prepare(import(rig, { sign = { -1, 1, -1 } }), rig, nil)
			T.eq(both.check and both.check.orientation, "mirrored in Z", "turned symmetric helmet")
			-- Blender axes left as they were: rig (x, y, z) shows as (-x, z, y).
			local swapped =
				GearPrepModel.prepare(import(pads, { perm = { 1, 3, 2 }, sign = { -1, 1, 1 } }), pads, nil)
			T.falsy(swapped.ok, "swapped refused")
			T.eq(
				swapped.check and swapped.check.orientation,
				"axes swapped (X = -rig X, Y = rig Z, Z = rig Y)",
				"swap"
			)
			local hswap =
				GearPrepModel.prepare(import(rig, { perm = { 1, 3, 2 }, sign = { -1, 1, 1 } }), rig, nil)
			T.eq(
				hswap.check and hswap.check.orientation,
				"axes swapped (X = rig X, Y = rig Z, Z = rig Y)",
				"helmet swap"
			)
			T.truthy(hasLine(swapped.errors, "axes or bbox wrong"), "size error listed")
		end,
	},
	{
		name = "rotated, missing, duplicate and extra meshes",
		run = function()
			local rig = rigOf("helmet_hc1")
			local rot = GearPrepModel.prepare(import(rig, { rotate = "Head_Rails" }), rig, nil)
			T.falsy(rot.ok, "rotated refused")
			T.truthy(hasLine(rot.errors, "Head_Rails: imported rotated"), "rotated named")
			local miss = GearPrepModel.prepare(import(rig, { drop = "Head_Harness" }), rig, nil)
			T.falsy(miss.ok, "missing refused")
			T.truthy(hasLine(miss.errors, "missing mesh Head_Harness"), "missing named")
			local dup = import(rig)
			local copy = dup:FindFirstChild("Head_Shell"):Clone()
			copy.Parent = dup
			local d = GearPrepModel.prepare(dup, rig, nil)
			T.falsy(d.ok, "duplicate refused")
			T.truthy(hasLine(d.errors, "duplicate mesh Head_Shell"), "duplicate named")
			local ex = GearPrepModel.prepare(import(rig, { extra = true, nest = true }), rig, nil)
			T.truthy(ex.ok, table.concat(ex.errors, "; "))
			T.truthy(hasLine(ex.warnings, "Cube.001: not in rig.json"), "extra warned")
			assertPrepared(rig, ex.model, CFrame.new(12, 3.5, -7))
		end,
	},
	{
		name = "a wrong box (Codex bbox off) is refused",
		run = function()
			local rig = rigOf("helmet_arc3")
			local src = import(rig)
			local cover = src:FindFirstChild("Head_Cover")
			cover.Size = cover.Size + Vector3.new(0, 0.2, 0)
			local r = GearPrepModel.prepare(src, rig, nil)
			T.falsy(r.ok, "refused")
			T.truthy(hasLine(r.errors, "Head_Cover: size"), "size named")
			T.eq(r.check and r.check.orientation, nil, "no orientation fits")
		end,
	},
	{
		name = "rotated import pivot: meshes judged in the pivot's space",
		run = function()
			local rig = rigOf("helmet_ballistic")
			local pivot = CFrame.new(4, 9, 1) * CFrame.Angles(0, math.rad(30), 0)
			local r = GearPrepModel.prepare(import(rig, { pivot = pivot, scale = 1.5 }), rig, nil)
			T.truthy(r.ok, table.concat(r.errors, "; "))
			assertPrepared(rig, r.model, pivot)
		end,
	},
	{
		name = "textures: pbr.json + uploaded ids make one SurfaceAppearance per mesh",
		run = function()
			local rig = rigOf("helmet_hc1")
			local pbr = serde.decode("json", fs.readFile(`{FIXTURES}/helmet_hc1.pbr.json`))
			local ids = idsFor(pbr)
			local names = { "Head_Harness", "Head_Rails", "Head_Shell" }
			local maps, missing = GearPrep.textures(names, pbr, ids)
			T.eq(#missing, 0, "nothing missing")
			local r = GearPrepModel.prepare(import(rig), rig, maps)
			T.truthy(r.ok, table.concat(r.errors, "; "))
			for _, p in (r.model :: any):GetChildren() do
				local sas = {}
				for _, c in p:GetChildren() do
					if c:IsA("SurfaceAppearance") then
						table.insert(sas, c)
					end
				end
				T.eq(#sas, 1, `{p.Name} one SurfaceAppearance`)
				local sa = sas[1]
				T.eq(sa.ColorMap, ids["textures_pbr/helmet_hc1_BaseColor.png"], "ColorMap")
				T.eq(sa.NormalMap, ids["textures_pbr/helmet_hc1_Normal.png"], "NormalMap")
				T.eq(sa.RoughnessMap, ids["textures_pbr/helmet_hc1_Roughness.png"], "RoughnessMap")
				T.eq(sa.MetalnessMap, ids["textures_pbr/helmet_hc1_Metalness.png"], "MetalnessMap")
				T.eq(sa.AlphaMode, roblox.Enum.AlphaMode.Overlay, "opaque meshes keep Overlay")
			end
			-- Missing uploads are all listed.
			ids["textures_pbr/helmet_hc1_Normal.png"] = nil
			ids["textures_pbr/helmet_hc1_Metalness.png"] = nil
			local _, miss = GearPrep.textures(names, pbr, ids)
			T.eq(
				table.concat(miss, ","),
				"textures_pbr/helmet_hc1_Metalness.png,textures_pbr/helmet_hc1_Normal.png",
				"missing list"
			)
			local _, noEntry = GearPrep.textures({ "Head_Visor" }, pbr, ids)
			T.eq(noEntry[1], "Head_Visor: no pbr.json entry", "mesh without pbr entry")
		end,
	},
	{
		name = "uploaded ids: path or upload-images.py stem keys, any id spelling",
		run = function()
			T.eq(GearPrep.assetUri("rbxassetid://55"), "rbxassetid://55", "uri")
			T.eq(GearPrep.assetUri("55"), "rbxassetid://55", "digits")
			T.eq(GearPrep.assetUri(55), "rbxassetid://55", "number")
			T.eq(
				GearPrep.assetUri({ assetId = "55", moderationState = "Approved" }),
				"rbxassetid://55",
				"object"
			)
			T.eq(GearPrep.assetUri("http://x/55"), nil, "junk")
			local ids = {
				["textures_pbr\\a_Normal.png"] = "rbxassetid://2",
				a_BaseColor = { assetId = "3" },
			}
			T.eq(GearPrep.lookupId(ids, "textures_pbr/a_Normal.png"), "rbxassetid://2", "backslash path")
			T.eq(GearPrep.lookupId(ids, "./textures_pbr/a_BaseColor.png"), "rbxassetid://3", "stem")
			T.eq(GearPrep.lookupId(ids, "textures_pbr/a_Roughness.png"), nil, "missing")
		end,
	},
	{
		name = "visor, shield and lens meshes get AlphaMode Transparency",
		run = function()
			T.truthy(GearPrep.isTransparent("Head_Visor"), "visor")
			T.truthy(GearPrep.isTransparent("Head_Lens"), "lens")
			T.falsy(GearPrep.isTransparent("Head_Shell"), "shell")
			local rig: GearPrep.Rig = {
				item = "test_visor",
				bodyCentres = { Head = { 0, 0.392, 0 } },
				meshes = {
					Head_Shell = { part = "Head", min = { -0.2, -0.1, -0.2 }, max = { 0.2, 0.25, 0.2 } },
					Head_Visor = { part = "Head", min = { -0.15, -0.12, -0.24 }, max = { 0.15, 0.05, -0.18 } },
				},
			}
			local m = {
				ColorMap = "rbxassetid://1",
				NormalMap = "rbxassetid://2",
				RoughnessMap = "rbxassetid://3",
				MetalnessMap = "rbxassetid://4",
			}
			local r = GearPrepModel.prepare(import(rig), rig, { Head_Shell = m, Head_Visor = m })
			T.truthy(r.ok, table.concat(r.errors, "; "))
			local model = r.model :: any
			local visor = model:FindFirstChild("Head_Visor"):FindFirstChildOfClass("SurfaceAppearance")
			T.eq(visor.AlphaMode, roblox.Enum.AlphaMode.Transparency, "visor alpha")
		end,
	},
	{
		name = "bad rig.json is refused before anything else",
		run = function()
			T.eq(GearPrep.validateRig(nil)[1], "rig.json is not an object", "nil")
			local errs = GearPrep.validateRig({
				item = "x",
				bodyCentres = { Head = { 0, 0, 0 } },
				meshes = {
					Head_A = { part = "Helmet", min = { 0, 0, 0 }, max = { 1, 1, 1 } },
					Head_B = { part = "UpperTorso", min = { 0, 0, 0 }, max = { 1, 1, 1 } },
					Head_C = { part = "Head", min = { 0, 2, 0 }, max = { 1, 1, 1 } },
				},
			})
			T.truthy(hasLine(errs, "Head_A: part Helmet is not an R15 body part"), "bad part")
			T.truthy(hasLine(errs, "Head_B: no bodyCentres entry for UpperTorso"), "no centre")
			T.truthy(hasLine(errs, "Head_C: max < min"), "inverted box")
		end,
	},
	{
		name = "the command line tool writes a Model that reads back prepared",
		run = function()
			local dir = "tests/.tmp_prepare_gear"
			if fs.isDir(dir) then
				fs.removeDir(dir)
			end
			fs.writeDir(dir)
			local rig = rigOf("helmet_hc1")
			local pbr = serde.decode("json", fs.readFile(`{FIXTURES}/helmet_hc1.pbr.json`))
			local ids = idsFor(pbr)
			ids["textures_pbr/helmet_hc1_Roughness.png"] = nil
			local pivot = CFrame.new(0, 20, 0)
			fs.writeFile(
				`{dir}/raw.rbxm`,
				roblox.serializeModel({ import(rig, { scale = 0.25, nest = true, pivot = pivot }) })
			)
			fs.writeFile(`{dir}/ids.json`, serde.encode("json", ids))
			local rigPath, pbrPath = `{FIXTURES}/helmet_hc1.rig.json`, `{FIXTURES}/helmet_hc1.pbr.json`
			local function run(pbrArg: string, idsArg: string, out: string)
				return process.exec("lune", {
					"run",
					"tools/prepare_gear.luau",
					`{dir}/raw.rbxm`,
					rigPath,
					pbrArg,
					idsArg,
					out,
				})
			end
			local ok, err = pcall(function()
				local missing = run(pbrPath, `{dir}/ids.json`, `{dir}/out.rbxm`)
				T.falsy(missing.ok, "missing upload fails")
				T.truthy(
					string.find(missing.stderr, "textures_pbr/helmet_hc1_Roughness.png", 1, true),
					missing.stderr
				)
				T.falsy(fs.isFile(`{dir}/out.rbxm`), "nothing written")

				ids["textures_pbr/helmet_hc1_Roughness.png"] = "rbxassetid://77"
				fs.writeFile(`{dir}/ids.json`, serde.encode("json", ids))
				local good = run(pbrPath, `{dir}/ids.json`, `{dir}/Gear/helmet_hc1.rbxm`)
				T.truthy(good.ok, good.stderr .. good.stdout)
				T.truthy(string.find(good.stdout, "Head_Shell -> Head", 1, true), good.stdout)
				local roots = roblox.deserializeModel(fs.readFile(`{dir}/Gear/helmet_hc1.rbxm`))
				T.eq(#roots, 1, "one root")
				assertPrepared(rig, roots[1], pivot)
				local sa = roots[1]:FindFirstChild("Head_Rails"):FindFirstChildOfClass("SurfaceAppearance")
				T.eq(sa.RoughnessMap, "rbxassetid://77", "map survives the file")
				T.eq(roots[1].WorldPivotData, pivot, "pivot saved")

				local plain = run("-", "-", `{dir}/plain.rbxm`)
				T.truthy(plain.ok, plain.stderr)
				local p = roblox.deserializeModel(fs.readFile(`{dir}/plain.rbxm`))[1]
				local kept = p:FindFirstChild("Head_Shell"):FindFirstChildOfClass("SurfaceAppearance")
				T.eq(kept and kept.ColorMap, "rbxassetid://1", "`-` keeps the import's maps")

				fs.writeFile(
					`{dir}/mirror.rbxm`,
					roblox.serializeModel({ import(rig, { sign = { 1, 1, -1 } }) })
				)
				local bad = process.exec("lune", {
					"run",
					"tools/prepare_gear.luau",
					`{dir}/mirror.rbxm`,
					rigPath,
					"-",
					"-",
					`{dir}/mirror_out.rbxm`,
				})
				T.falsy(bad.ok, "mirrored import fails")
				T.truthy(string.find(bad.stderr, "mirrored in Z", 1, true), bad.stderr)
				T.falsy(fs.isFile(`{dir}/mirror_out.rbxm`), "nothing written for the mirror")
			end)
			fs.removeDir(dir)
			if not ok then
				error(err, 0)
			end
		end,
	},
}
