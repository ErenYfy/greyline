--!strict
-- Which models make up a gun with its parts, and where each one goes.
local Build = require("./Build")
local Data = require("./Data/Guns")
local Guns = require("../Guns")
local Hinges = require("./Hinges")
local ItemTypes = require("../Items/Types")

export type Piece = { part: BasePart, name: string, rest: CFrame }
type Find = (shelf: string, id: string) -> Instance? -- Models.find

local Pieces = {}

-- Places on the rail over a feed cover.
local ON_COVER = { optic = true, magnifier = true, offset = true, clipon = true, irons = true }

local function basePart(root: Instance, visit: (part: BasePart) -> ())
	for _, part in root:GetDescendants() do
		if part:IsA("BasePart") then
			visit(part)
		end
	end
	if root:IsA("BasePart") then
		visit(root)
	end
end

-- A model, or its light version when that is wanted and there is one.
local function pick(find: Find, shelf: string, id: string, light: boolean?): Instance?
	return (if light then find(`{shelf}Lite`, id) else nil) or find(shelf, id)
end

-- The models it takes, as "shelf/id".
function Pieces.needs(id: string, item: ItemTypes.Item?, light: boolean?): { string }
	local tail = if light then "Lite" else ""
	local names = { `Guns{tail}/{id}` }
	for _, fitted in if item then Build.layout(item).parts else {} do
		table.insert(names, `GunParts{tail}/{fitted.id}`)
	end
	return names
end

-- Some parts are pieces of the gun they come with: which gun, and which meshes.
function Pieces.builtIn(part: string): (string?, { string })
	for id, gun in Data do
		if gun.art[part] then
			return id, gun.art[part]
		end
	end
	return nil, {}
end

-- Every piece of the gun with the parts that are on the item, in the gun's own
-- space. Pieces of the magazine are called "Magazine". The parts returned are
-- the originals: clone them. `light` is for guns that nobody looks at up close,
-- in other hands and on the ground.
function Pieces.of(find: Find, id: string, item: ItemTypes.Item?, light: boolean?): { Piece }
	local layout = if item then Build.layout(item) else nil
	local pieces: { Piece } = {}
	local gun = Guns.get(id)
	local ownMagazine = true
	local legs: Hinges.Hinge? = nil -- of a bipod that belongs to the gun
	for _, fitted in if layout then layout.parts else {} do
		local hinged = Hinges.list[fitted.id]
		if hinged and hinged.at == nil then
			legs = hinged
		end
		local model = pick(find, "GunParts", fitted.id, light)
		if model then
			local name = fitted.id
			if fitted.kind == "magazine" then
				ownMagazine = false
				name = "Magazine"
			elseif fitted.kind == "charging" then
				name = "ChargingHandle"
			elseif fitted.kind == "handguard" and gun and gun.action == "pump" then
				name = "Pump"
			elseif gun and gun.drill.rail and ON_COVER[string.split(fitted.path, "/")[1]] then
				name = "Cover" -- goes up with it
			end
			basePart(model, function(part)
				if fitted.without[part.Name] then
					return
				end
				local rest = fitted.frame * part.CFrame
				if part.Name == "SightFront" then
					rest = fitted.frame * CFrame.new(0, 0, -fitted.stretch) * part.CFrame
				end
				local hinge = Hinges.list[fitted.id]
				if hinge and hinge.at and hinge.legs[part.Name] then
					rest = fitted.frame * Hinges.folded(hinge, hinge.at) * part.CFrame
					table.insert(pieces, { part = part, name = "Bipod", rest = rest })
					return
				end
				table.insert(pieces, { part = part, name = name, rest = rest })
			end)
		elseif fitted.kind ~= "magazine" then
			warn(`[Guns] no model for {fitted.id} on the shelf GunParts`)
		end
	end
	local source = pick(find, "Guns", id, light)
	if source == nil then
		return {}
	end
	basePart(source, function(part)
		local moved = if layout then layout.own[part.Name] else nil
		if moved ~= false and (ownMagazine or part.Name ~= "Magazine") then
			local rest = if moved then (moved :: CFrame) * part.CFrame else part.CFrame
			if part.Name == "Bipod" and legs and gun then
				rest = Hinges.folded(legs, gun.rig.pivots.Bipod) * rest
			end
			table.insert(pieces, { part = part, name = part.Name, rest = rest })
		end
	end)
	return pieces
end

return Pieces
