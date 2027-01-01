--!strict
-- Plays an evening in the lobby with the real client code (tests/clicker) and counts
-- which pictures and meshes of guns, gear and items are drawn, and so stay loaded, on
-- every page:
--
--   lune run tools/speed/evening.luau <out>/manifest.json <icons.json> [guns in the stash]
--
-- The manifest is the one of tools/upload/export.py, icons.json has the size of every
-- item picture in pixels. A picture counts once, however often it is there.
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local clicker = require("../../tests/clicker")
local harness = require("../../tests/harness")
local typical = require("../preview/typical")
local Fit = harness.shared("Gunsmith/Fit")
local Guns = harness.shared("Guns")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Pictures = harness.shared("Items/Pictures")

assert(process.args[2], "usage: evening.luau <manifest.json> <icons.json> [guns]")
local manifest: any = serde.decode("json", fs.readFile(process.args[1]))
local icons: any = serde.decode("json", fs.readFile(process.args[2]))
local GUNS = tonumber(process.args[3] or "20") :: number
local BYTES = 1.33 -- of a pixel on the graphics card, with its smaller copies

local bytes: { [string]: number } = {} -- of each picture, by its id
for id, size in icons do
	if Pictures[id] then
		bytes[Pictures[id]] = size[1] * size[2] * BYTES
	end
end

local function model(name: string, make: any): any
	local way = string.split(name, "/")
	local meshes = (manifest.models[way[1]] or {})[way[2]]
	if meshes == nil then
		return nil
	end
	local made = make("Model", way[2])
	for mesh, about in meshes do
		local part = make("MeshPart", mesh, made)
		part.Size = roblox.Vector3.new(table.unpack(about.size))
		part.CFrame = roblox.CFrame.new()
		part:SetAttribute("Mesh", name .. "/" .. mesh)
		part:SetAttribute("Triangles", about.triangles)
		local marks = {}
		for _, mark in about.textures do
			bytes[mark] = manifest.pictures[mark].pixels ^ 2 * BYTES
			table.insert(marks, mark)
		end
		part:SetAttribute("Marks", table.concat(marks, " "))
	end
	return made
end

type Count = { pictures: { [string]: boolean }, meshes: { [string]: number }, icons: number, parts: number }
local function new(): Count
	return { pictures = {}, meshes = {}, icons = 0, parts = 0 }
end

local function look(thing: any, into: Count)
	for _, child in thing:GetChildren() do
		if
			(child:IsA("GuiObject") and not child.Visible) or (child:IsA("ScreenGui") and not child.Enabled)
		then
			continue
		end
		if child:IsA("ImageLabel") and child.Image ~= "" then
			into.pictures[child.Image] = true
			into.icons += 1
		elseif child:IsA("MeshPart") then
			local mesh = child:GetAttribute("Mesh")
			if mesh then
				into.parts += 1
				into.meshes[mesh] = child:GetAttribute("Triangles")
				for _, mark in string.split(child:GetAttribute("Marks"), " ") do
					into.pictures[mark] = true
				end
			end
		end
		look(child, into)
	end
end

local function sum(count: Count): (number, number, number, number)
	local all, pictures, triangles, meshes = 0, 0, 0, 0
	for id in count.pictures do
		pictures += 1
		all += bytes[id] or 0
	end
	for _, n in count.meshes do
		triangles += n
		meshes += 1
	end
	return all / 1e6, pictures, triangles, meshes
end

local function say(name: string, count: Count)
	local all, pictures, triangles, meshes = sum(count)
	print(
		string.format(
			"  %-26s %6.1f MB  %4d pictures  %4d meshes  %7d triangles  (%d parts)",
			name,
			all,
			pictures,
			meshes,
			triangles,
			count.parts
		)
	)
end

local function report(c: any, step: string)
	local m = c.m
	print(step)
	local all = new()
	for _, gui in m.player.PlayerGui:GetChildren() do
		if gui:IsA("ScreenGui") and gui.Enabled then
			local one = new()
			look(gui, one)
			if next(one.pictures) or next(one.meshes) then
				say(`screen {gui.Name}`, one)
			end
			look(gui, all)
		end
	end
	local world = new()
	look(m.workspace, world)
	look(m.workspace, all)
	say("world", world)
	say("ALL DRAWN", all)
	local shelf = new()
	local assets = m.storage:FindFirstChild("Assets")
	if assets then
		look(assets, shelf)
		say("(on the shelf)", shelf)
	end
	print(`  {m.alive} instances alive`)
end

local c = clicker.new(5, 1920, 1080, "some", model)
report(c, "== the start, with the introduction open")

local made = 0
local function built(i: number): any
	local list = Guns.list
	local item: any = { uid = `gun{i}`, id = list[1 + (i * 7) % #list].id }
	local function uid(): string
		made += 1
		return `part{made}`
	end
	Fit.factory(item, uid)
	typical(item, i, uid)
	return item
end

-- A stash full of guns as players build them.
for i = 1, GUNS do
	if Inventory.add(c.data.stash, built(i)) then
		print(`  no room for gun {i}`)
		break
	end
end
c.world.load("InventoryServer").touched(c.player)
c:wait(1)

local function press(name: string, arg: any)
	for _, each in c:buttons() do
		if each.action.name == name and (arg == nil or each.action.arg == arg) then
			c:click(each)
			return
		end
	end
	error(`no button {name} {arg}`)
end

press("back")
c:wait(20)
report(c, "== the main menu after 20 s")
for _, page in { "stash", "guns", "traders", "hideout", "market", "handbook", "stash", "raid" } do
	press("go", page)
	c:wait(8)
	report(c, `== {page}`)
end

-- What the kept pictures are made of.
do
	local kept, guns = new(), new()
	local gui = c.m.player.PlayerGui:FindFirstChild("Warm")
	for _, child in gui:GetChildren() do
		if child:IsA("ImageLabel") then
			kept.pictures[child.Image] = true
		else
			look(child, guns)
		end
	end
	print("== what is kept ready")
	say("item pictures", kept)
	say("guns from parts, hideout", guns)
end

-- In the test copies the raid is in the same place.
c.m.player:SetAttribute("InRaid", true)
c:wait(1)
report(c, "== the lobby's things while one is in a raid, in a copy with both in one place")

-- A raid: the real place, where nothing of the lobby is left.
local r = clicker.fighter(3, 1920, 1080, { models = model } :: any)
r:wait(20)
report(r, "== a raid after 20 s")
for _ = 1, 3 do
	r.m.key("Tab")
	r:wait(3)
	r.m.key("Tab")
	r:wait(3)
end
report(r, "== the gear opened and shut three times")

-- Every gun there is in the hands once, one after another: what stays of them?
local person = r.world.load("InventoryServer").person(r.player)
for i = 1, #Guns.list do
	person.parts.primary = built(1000 + i)
	r.world.load("InventoryServer").touched(r.player)
	r.m.key("One")
	r:wait(1.5)
	if i == 1 or i == 10 then
		report(r, `== {i} guns later`)
	end
end
report(r, "== all guns were in the hands, right after the last")
r:wait(20)
report(r, "== and 20 s later")
