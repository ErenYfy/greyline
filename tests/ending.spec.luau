--!strict
-- What the end of a raid tells: who killed you and from where, and what you
-- brought out.
local harness = require("./harness")
local EndLayout = harness.shared("Raid/EndLayout")
local Haul = harness.shared("Raid/Haul")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kinds = harness.shared("Ai/Kinds")
local Story = harness.shared("Raid/Story")
local Vector3 = harness.Vector3

local ORIGIN, NORTH, EAST = Vector3.new(0, 0, 0), Vector3.new(0, 0, -1), Vector3.new(1, 0, 0)

local function blow(name: string, from: any): any
	return { name = name, weapon = "Rifle", from = from, at = ORIGIN, facing = NORTH }
end

local function words(sheet: { any }): string
	local list = {}
	for _, e in sheet do
		table.insert(list, e.text or "")
	end
	return table.concat(list, " | ")
end

return {
	["where a shot came from, as you stood and on the compass"] = function()
		local far = Vector3.new(0, 0, 100)
		assert(Story.from(far, ORIGIN, NORTH) == "Behind you, south")
		assert(Story.from(far, ORIGIN, EAST) == "On your right, south")
		assert(Story.from(-far, ORIGIN, NORTH) == "In front of you, north")
		assert(Story.from(-far, ORIGIN, EAST) == "On your left, north")
		assert(Story.from(Vector3.new(60, 30, 60), ORIGIN, NORTH):find("south%-east, from above"))
		assert(Story.from(Vector3.new(0, -20, 5), ORIGIN, NORTH):find("from below"))
		assert(not Story.from(Vector3.new(0, 10, 300), ORIGIN, NORTH):find("above"), "hardly higher")
		assert(Story.from(ORIGIN, ORIGIN, NORTH) == "Right next to you")
	end,
	["every enemy has a name to put on the page"] = function()
		assert(Story.enemy("drifter") == "A drifter" and Story.enemy(nil) == "A drifter")
		for id in Kinds.all do
			assert(string.match(Story.enemy(id), "^%u"), id)
		end
	end,
	["both sides of a fight are counted, and the others apart"] = function()
		local log = Story.new()
		local me, him, other = {}, {}, {}
		Story.note(log, me, him, "leftArm", blow("A drifter", Vector3.new(0, 0, 357)), 1)
		Story.note(log, me, him, "leftArm", blow("A drifter", Vector3.new(0, 0, 357)), 1.01) -- a pellet
		Story.note(log, me, him, "thorax", blow("A drifter", Vector3.new(0, 0, 35.7)), 2)
		Story.note(log, me, other, "head", blow("Somebody", EAST), 2)
		Story.note(log, him, me, "stomach", blow("Me", ORIGIN), 2)
		local tale = Story.tell(log, me, him)
		assert(tale.name == "A drifter" and tale.metres == 10, "the last blow counts")
		assert(tale.you.leftArm == 1 and tale.you.thorax == 1 and tale.you.head == nil)
		assert(tale.them.stomach == 1 and tale.others == 1)
		assert(Story.tell(log, him, other) == nil)
		Story.note(log, me, me, "thorax", blow("Me", ORIGIN), 3)
		assert(Story.tell(log, me, me) == nil, "your own grenade")
	end,
	["finds are counted with what is on them, most valuable first"] = function()
		local person = Inventory.new("bandage", "p")
		person.id = "@person"
		local function thing(id: string, uid: string, found: boolean): any
			local item = Inventory.new(id, uid)
			item.found = found
			return item
		end
		local gun, own = thing("bandage", "gun", true), thing("bandage", "own", false)
		gun.parts = { sight = thing("marks", "part", true) }
		own.parts = { sight = thing("marks", "new", true) }
		person.parts, person.grids = { a = gun, b = own }, { { { item = thing("bandage", "two", true) } } }
		local list = Haul.of(person)
		local price = Items.get("bandage").price
		local marks = Items.get("marks").price * Inventory.count(gun.parts.sight)
		assert(#list == 2, `{#list}`)
		assert(Haul.worth(list) == math.floor(2 * price + marks) + math.floor(marks))
		assert(list[1].worth >= list[2].worth)
	end,
	["getting out: the world goes dark, then the finds land one by one"] = function()
		local haul = {}
		for i = 1, 3 do
			table.insert(haul, { id = "bandage", count = 1, worth = 100 * i })
		end
		local result: any = { outcome = "extracted", exit = "Bus Stop", time = 90, players = 0, enemies = 1 }
		result.found, result.haul, result.backAt, result.mates = 600, haul, 100, 0
		local view: any = { width = 1920, height = 941, now = 60, result = result, gained = 5, xp = 5 }
		local function at(since: number?): string
			local sheet: any = {}
			view.since = since
			EndLayout.draw(sheet, view, 0.87)
			return words(sheet)
		end
		assert(at(0) == "", "still in the world")
		assert(not at(1):find("YOU GOT OUT"))
		assert(not at(EndLayout.LEAVE):find("Back to"))
		assert(at(EndLayout.LEAVE + 0.9):find("0 Marks") and at(EndLayout.LEAVE + 0.9):find("Back to"))
		assert(at(30):find("600 Marks") and at(nil):find("600 Marks") and at(nil):find("Bus Stop"))
		local before = 0
		for i = 0, 100 do
			local laid = EndLayout.laid(i / 10, 3)
			assert(laid >= before and laid <= 3)
			before = laid
		end
		assert(before == 3)
	end,
	["dying: the page fits, with and without somebody to blame"] = function()
		local result: any = { outcome = "died", time = 90, players = 0, enemies = 1, found = 0, haul = {} }
		result.backAt, result.mates = 100, 2
		local tale = Story.new()
		local me, him = {}, {}
		Story.note(tale, me, him, "head", blow("A soldier of the cordon", Vector3.new(0, 0, 357)), 1)
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 800, 600 }, { 3840, 2160 } } do
			for _, told in { false, Story.tell(tale, me, him) } :: { any } do
				local sheet: any = {}
				EndLayout.draw(sheet, {
					width = size[1],
					height = size[2],
					now = 60,
					result = result,
					death = { reason = "Shot in the head", shown = 1, tale = told or nil },
					gained = 5,
					xp = 5,
				}, math.max(0.6, math.min(size[1] / 1920, size[2] / 1080)))
				for _, e in sheet :: { any } do
					local fits = e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] and e.y + e.h <= size[2]
					assert(fits, `{e.text} at {size[1]}`)
				end
				assert((words(sheet):find("100 metres") ~= nil) == (told ~= false))
			end
		end
	end,
}
