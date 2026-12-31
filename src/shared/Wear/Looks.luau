--!strict
-- Who a player's soldier is: the name they typed and the face, skin, hair and
-- beard they picked. Only looks. Saved with the player, sent as one short text.
local Looks = {}

export type Colour = { number }
export type Choice = { id: string, name: string }
export type Look = { face: string, skin: number, hair: string, tone: number, beard: string }
export type Soldier = { name: string, look: string, voice: string? } -- nobody talks yet
-- One model on the head: `only` is the one mesh of it to show.
export type Piece = { id: string, only: string?, colour: Colour }

Looks.faces = {
	{ id = "calm", name = "Calm" },
	{ id = "hard", name = "Scarred" },
	{ id = "tired", name = "Tired" },
	{ id = "sharp", name = "Sharp" },
	{ id = "soft", name = "Young" },
	{ id = "old", name = "Old" },
	{ id = "smirk", name = "Smirking" },
	{ id = "angry", name = "Angry" },
	{ id = "freckled", name = "Freckled" },
	{ id = "blind", name = "Blind eye" },
	{ id = "paint", name = "War paint" },
	{ id = "plaster", name = "Broken nose" },
	{ id = "cold", name = "Cold" },
	{ id = "bright", name = "Wide awake" },
	{ id = "heavy", name = "Grim" },
	{ id = "steady", name = "Steady" },
	{ id = "worn", name = "Weathered" },
	{ id = "cut", name = "Stitched up" },
} :: { Choice }

Looks.hairs = {
	{ id = "crew", name = "Short fringe" },
	{ id = "tight", name = "High and tight" },
	{ id = "buzz", name = "Buzz cut" },
	{ id = "shaved", name = "Shaved" },
	{ id = "none", name = "Bald" },
	{ id = "receding", name = "Receding" },
	{ id = "parted", name = "Side part" },
	{ id = "swept", name = "Combed back" },
	{ id = "quiff", name = "Quiff" },
	{ id = "undercut", name = "Undercut" },
	{ id = "messy", name = "Messy" },
	{ id = "curly", name = "Curly" },
	{ id = "afro", name = "Afro" },
	{ id = "braids", name = "Braids" },
	{ id = "dreads", name = "Dreadlocks" },
	{ id = "mohawk", name = "Mohawk" },
	{ id = "knot", name = "Top knot" },
	{ id = "tied", name = "Tied back" },
	{ id = "bob", name = "Chin length" },
	{ id = "bangs", name = "Fringe" },
	{ id = "long", name = "Long" },
} :: { Choice }

Looks.beards = {
	{ id = "none", name = "None" },
	{ id = "shadow", name = "Unshaven" },
	{ id = "stubble", name = "Stubble" },
	{ id = "moustache", name = "Moustache" },
	{ id = "handlebar", name = "Handlebar" },
	{ id = "horseshoe", name = "Horseshoe" },
	{ id = "goatee", name = "Goatee" },
	{ id = "chops", name = "Sideburns" },
	{ id = "boxed", name = "Trimmed beard" },
	{ id = "full", name = "Full beard" },
	{ id = "grown", name = "Long beard" },
	{ id = "braided", name = "Braided beard" },
} :: { Choice }

Looks.skins = {
	{ 246, 218, 198 },
	{ 240, 206, 180 },
	{ 214, 174, 142 },
	{ 190, 140, 105 },
	{ 158, 110, 78 },
	{ 120, 78, 54 },
	{ 96, 62, 46 },
	{ 72, 47, 37 },
} :: { Colour }

Looks.tones = {
	{ 28, 25, 24 },
	{ 58, 42, 32 },
	{ 96, 62, 38 },
	{ 122, 48, 30 },
	{ 146, 82, 44 },
	{ 184, 146, 92 },
	{ 214, 190, 144 },
	{ 232, 220, 196 },
	{ 146, 142, 136 },
	{ 214, 212, 206 },
} :: { Colour }

-- What the skin and hair are really painted with. The game's light makes brown
-- redder and darker, so these are greyer than the colour one clicks on; measured
-- from pictures of the creation screen in Studio.
local SKINS = {
	{ 249, 216, 196 },
	{ 244, 203, 177 },
	{ 209, 165, 140 },
	{ 177, 132, 106 },
	{ 145, 107, 84 },
	{ 111, 81, 64 },
	{ 92, 69, 57 },
	{ 70, 56, 49 },
} :: { Colour }
local TONES = {
	{ 28, 28, 30 },
	{ 56, 52, 45 },
	{ 92, 68, 50 },
	{ 113, 57, 43 },
	{ 133, 84, 56 },
	{ 170, 137, 96 },
	{ 209, 183, 142 },
	{ 238, 218, 194 },
	{ 133, 134, 134 },
	{ 209, 210, 204 },
} :: { Colour }

Looks.DEFAULT = { face = "calm", skin = 3, hair = "crew", tone = 2, beard = "none" } :: Look

Looks.SHORTEST, Looks.LONGEST = 3, 18 -- letters in a name

local function has(list: { Choice }, id: unknown): boolean
	for _, choice in list do
		if choice.id == id then
			return true
		end
	end
	return false
end

function Looks.write(look: Look): string
	return `{look.face},{look.skin},{look.hair},{look.tone},{look.beard}`
end

-- nil when it isn't one of ours.
function Looks.read(text: unknown): Look?
	if type(text) ~= "string" or #text > 60 then
		return nil
	end
	local part = string.split(text, ",")
	local skin, tone = tonumber(part[2]), tonumber(part[4])
	if
		#part ~= 5
		or not (has(Looks.faces, part[1]) and has(Looks.hairs, part[3]) and has(Looks.beards, part[5]))
		or skin == nil
		or tone == nil
		or Looks.skins[skin] == nil
		or Looks.tones[tone] == nil
	then
		return nil
	end
	return { face = part[1], skin = skin, hair = part[3], tone = tone, beard = part[5] }
end

-- Letters of any European language, numbers, and what stands between them.
local function allowed(code: number): boolean
	return code >= 48 and code <= 57
		or code >= 65 and code <= 90
		or code >= 97 and code <= 122
		or code >= 0xC0 and code <= 0x24F and code ~= 0xD7 and code ~= 0xF7
		or code == 32
		or code == 39
		or code == 45
		or code == 46
		or code == 95
end

-- The name as it will be saved, or nil and what is wrong with it.
function Looks.name(typed: unknown): (string?, string?)
	if type(typed) ~= "string" or #typed > 200 or utf8.len(typed) == nil then
		return nil, "That name can't be used"
	end
	local text = string.gsub(typed, "%s+", " ")
	text = string.gsub(string.gsub(text, "^ ", ""), " $", "")
	local letters, long = 0, 0
	for _, code in utf8.codes(text) do
		if not allowed(code) then
			return nil, "Only letters, numbers, spaces and - . _ '"
		end
		long += 1
		letters += if code >= 65 and code ~= 95 then 1 else 0
	end
	if long < Looks.SHORTEST then
		return nil, `At least {Looks.SHORTEST} letters`
	elseif long > Looks.LONGEST then
		return nil, `At most {Looks.LONGEST} letters`
	elseif letters == 0 then
		return nil, "A name needs a letter"
	end
	return text, nil
end

-- One step forward or back in a list, round and round.
function Looks.step(list: { Choice }, id: string, by: number): string
	for i, choice in list do
		if choice.id == id then
			return list[(i - 1 + by) % #list + 1].id
		end
	end
	return list[1].id
end

function Looks.nameOf(list: { Choice }, id: string): string
	for _, choice in list do
		if choice.id == id then
			return choice.name
		end
	end
	return ""
end

-- `roll(n)` is a whole number from 1 to n.
function Looks.random(roll: (most: number) -> number): Look
	return {
		face = Looks.faces[roll(#Looks.faces)].id,
		skin = roll(#Looks.skins),
		hair = Looks.hairs[roll(#Looks.hairs)].id,
		tone = roll(#Looks.tones),
		beard = Looks.beards[roll(#Looks.beards)].id,
	}
end

local WHITE: Colour = { 255, 255, 255 }
-- Lies flat on the skin, so it fits under anything.
local PAINTED = { shaved = true, buzz = true, stubble = true, shadow = true }
-- Only on top; around it the head is shaved, and under a hat nothing else is seen.
local SHAVEN = { mohawk = true, tight = true, knot = true, undercut = true }

-- What goes on the head. Under a hat or helmet only the hair below its edge is
-- shown, and no beard sticks out of a mask.
function Looks.pieces(look: Look, covered: boolean, masked: boolean): { Piece }
	local skin, tone = SKINS[look.skin] or WHITE, TONES[look.tone] or WHITE
	local pieces: { Piece } = { { id = `head_{look.face}`, colour = skin } }
	if SHAVEN[look.hair] then
		table.insert(pieces, { id = "hair_shaved", colour = tone })
	end
	if look.hair ~= "none" and not (SHAVEN[look.hair] and covered) then
		local only = if PAINTED[look.hair] then nil elseif covered then "Head_Under" else "Head_Hair"
		table.insert(pieces, { id = `hair_{look.hair}`, only = only, colour = tone })
	end
	if look.beard ~= "none" and (PAINTED[look.beard] or not masked) then
		table.insert(pieces, { id = `beard_{look.beard}`, colour = tone })
	end
	return pieces
end

return Looks
