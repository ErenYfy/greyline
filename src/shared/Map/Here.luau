--!strict
-- Which parts of Halvard the game has right now. Quests only send somebody to
-- places, ways out and enemies that are there.
--
-- Read from Workspace: `Places` lists the parts ("station_street,miners_flats"),
-- or `Chart` names a single one. With neither it is the whole old town. `Foes`
-- lists enemies that came later than what is written down in Progress/Zones, and
-- `At_<part>` (a CFrame) says where a part was put when it isn't where it was made.
local Here = {}

export type Read = (attribute: string) -> unknown

Here.OLD = "halvard"

local parts: { [string]: boolean } = { [Here.OLD] = true }
local foes: { [string]: boolean } = {}
local moved: { [string]: CFrame } = {}

Here.version = 0 -- another number whenever something changed

local function words(text: unknown): { [string]: boolean }
	local list: { [string]: boolean } = {}
	for word in string.gmatch(if type(text) == "string" then text else "", "[%w_]+") do
		list[word] = true
	end
	return list
end

-- Takes over what `read` says about the attributes above.
function Here.set(read: Read)
	local places = words(read("Places"))
	if next(places) == nil then
		places = words(read("Chart"))
	end
	if next(places) == nil then
		places = { [Here.OLD] = true }
	end
	parts, foes, moved = places, words(read("Foes")), {}
	for id in parts do
		local at = read(`At_{id}`)
		if typeof(at) == "CFrame" then
			moved[id] = at
		end
	end
	Here.version += 1
end

local NAMES: { [string]: string } =
	{ station_street = "Station Street", miners_flats = "Miners' flats", station = "Railway station" }

-- What a part of the map is called; nil for the old town, whose areas have names.
function Here.name(part: string?): string?
	return if part then NAMES[part] else nil
end

function Here.has(part: string): boolean
	return parts[part] == true
end

-- Whether this enemy was added on top of what the parts have anyway.
function Here.foe(kind: string): boolean
	return foes[kind] == true
end

-- From where a part was made to where it stands.
function Here.at(part: string): CFrame
	return moved[part] or CFrame.identity
end

-- Follows the attributes of Workspace, now and when they change.
function Here.follow(world: Instance)
	local function read()
		Here.set(function(name)
			return world:GetAttribute(name)
		end)
	end
	read()
	for _, name in { "Places", "Chart", "Foes" } do
		world:GetAttributeChangedSignal(name):Connect(read)
	end
end

return Here
