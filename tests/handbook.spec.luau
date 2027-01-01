--!strict
-- The handbook: everything is in it once, and what it says is so.
local harness = require("./harness")

local Handbook = harness.shared("Menu/Handbook")
local HandbookLayout = harness.shared("Menu/HandbookLayout")
local Hideout = harness.shared("Hideout")
local Items = harness.shared("Items")
local There = harness.shared("Items/There")
local Quests = harness.shared("Progress/Quests")
local Traders = harness.shared("Traders")

local function view(id: string, width: number, height: number): any
	return {
		width = width,
		height = height,
		shelf = (Handbook.find(id)),
		item = Traders.make(id, function()
			return "book"
		end),
		scroll = 0,
		solid = false,
		wanted = false,
		marked = function()
			return false, false
		end,
		have = 0,
		progress = Quests.new(),
		home = Hideout.new(),
		keys = true,
	}
end

return {
	["every item stands in it once"] = function()
		local seen, count = {}, 0
		for _, shelf in Handbook.shelves() do
			local own = 0
			assert(#shelf.groups <= 10, `the list on the left is too long: {shelf.name}`)
			for _, group in shelf.groups do
				assert(#group.items > 0)
				for _, def in group.items do
					assert(seen[def.id] == nil, def.id)
					seen[def.id] = true
					own += 1
				end
			end
			assert(own == shelf.count)
			count += own
		end
		local there = 0
		for _, def in Items.list do
			there += if There.is(def) then 1 else 0
		end
		assert(count == there, `{count} of {there}`)
	end,

	["what goes together says so on both sides"] = function()
		for _, id in { "vk47_bastion", "mag_ar556_30", "ammo_556_ap", "optic_holo_box", "helmet_varrow_hc" } do
			local with = Handbook.fits(id)
			assert(#with > 0, id)
			for _, other in with do
				local def, own = Items.get(other), Items.get(id)
				-- A gun has hundreds of parts, so it only names magazines and rounds.
				if not (own.part and def.gun) then
					assert(table.find(Handbook.fits(other), id), `{id} and {other}`)
				end
			end
		end
	end,

	["it knows who sells a thing and what it is for"] = harness.story(function()
		assert(#Handbook.sold("copper_wire") > 0)
		local needed = Handbook.needed("copper_wire", nil, Hideout.new())
		assert(needed[1].state == "now", "the generator needs it first")
		for _, quest in Quests.list do
			for i, task in quest.tasks do
				if task.kind == "give" and not task.any and Quests.possible(quest.id) then
					local progress = Quests.new()
					local text = `Quest: {quest.name}`
					local before, after = false, false
					for _, line in Handbook.needed(task.item, progress) do
						before = before or (line.text == text and line.state == nil)
					end
					local counts = table.create(#quest.tasks, 0)
					counts[i] = Quests.needed(task)
					progress.quests[quest.id] = { counts = counts }
					for _, line in Handbook.needed(task.item, progress) do
						after = after or (line.text == text and line.state == "done")
					end
					assert(before and after, `{quest.name}: {task.item}`)
				end
			end
		end
	end),

	["every item's page fits on every screen"] = function()
		for _, size in { { 1920, 1080 }, { 1280, 720 }, { 2560, 1080 }, { 1096, 663 } } do
			local s = math.min(size[1] / 1920, size[2] / 1080)
			for i, def in Items.list do
				if i % 9 ~= 0 and size[1] ~= 1920 then
					continue
				end
				local out = HandbookLayout.solve(view(def.id, size[1], size[2]))
				local foot = size[2] - 60 * s
				for _, e in out.sheet do
					if e.action and e.action.name ~= "go" and e.cut == nil then
						assert(
							e.y + e.h <= foot and e.x + e.w <= size[1] and e.x >= 0,
							`{def.id}: {e.action.name}`
						)
					end
				end
			end
		end
	end,
}
