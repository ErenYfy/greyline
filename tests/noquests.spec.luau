--!strict
-- The game as it is until the story comes: no trace of quests, and nothing that
-- can't be reached without them.
local clicker = require("./clicker")
local harness = require("./harness")

local Deals = harness.shared("Traders/Deals")
local Features = harness.shared("Features")
local Levels = harness.shared("Progress/Levels")
local Look = harness.shared("Menu/Look")
local Mail = harness.shared("Progress/Mail")
local People = harness.shared("Traders/People")
local Quests = harness.shared("Progress/Quests")
local Traders = harness.shared("Traders")

return {
	["the switch is off"] = function()
		assert(Features.quests == false)
	end,

	["no page of the lobby says a word about quests"] = function()
		local c = clicker.new(3, 1920, 1080)
		local pages: { string } = { "raid" }
		for _, list in { Look.big(), Look.more } do
			for _, page in list do
				table.insert(pages, page.page)
			end
		end
		local function read(where: string)
			c:wait(0.3)
			for _, shown in c:front() do
				for _, e in shown.sheet do
					local text = string.lower(e.text or "")
					assert(string.find(text, "quest") == nil, `{where}: {e.text}`)
					local action = e.action
					assert(
						action == nil or (action.name ~= "quest" and action.arg ~= "quests"),
						`{where}: a way to the quests`
					)
				end
			end
		end
		local function press(name: string, arg: any?)
			for _, each in c:buttons() do
				if each.action.name == name and (arg == nil or each.action.arg == arg) then
					c:click(each)
					return
				end
			end
			error(`no {name} {arg}`)
		end
		read("start")
		press("back")
		for _, page in pages do
			if page ~= "raid" then
				press("go", page)
			end
			read(page)
			if page == "traders" then
				press("trader", "tinker")
				read("tinker")
			elseif page == "player" then
				press("playerTab", "awards")
				read("awards")
			elseif page == "messages" then
				for _, trader in People.list do
					press("who", trader.id)
					read(`letter of {trader.id}`)
				end
			end
		end
	end,

	["everything a trader has opens with your level and trading alone"] = function()
		local progress = Quests.new()
		progress.xp = Levels.start(Traders.PLAYER[4])
		for _, trader in Traders.list do
			local record = { rep = 0, traded = trader.traded[4], restock = 0, bought = {} }
			assert(Deals.level(record, progress, trader.id) == 4, trader.id)
			local waits = People.quests[trader.id] or {}
			for _, offer in Traders.offers(trader.id) do
				assert(Deals.open(record, progress, offer), `{offer.id} at {trader.id} stays shut`)
				-- What a quest used to bring isn't there on the first day.
				assert(waits[offer.item] == nil or offer.level > 1, `{offer.id} is there at once`)
			end
			record.traded = 0
			assert(Deals.level(record, progress, trader.id) == 1, "without trading")
		end
	end,

	["a quest from an older save is kept, but stands still"] = function()
		local progress = Quests.new()
		progress.quests.qm_first = { counts = { 1 } }
		Quests.tidy(progress, 1767200000)
		assert(progress.quests.qm_first.counts[1] == 1, "it is gone")
		assert(#Quests.running(progress) == 0 and #Quests.offered("quartermaster") == 0)
		assert(not Quests.take(progress, "ilse_bandages", 1767200000))
		harness.story(function()
			assert(#Quests.running(progress) == 1, "it doesn't come back")
		end)()
	end,

	["every trader says hello once, and old letters about quests aren't shown"] = function()
		local state = Mail.new()
		local world = { progress = Quests.new(), traders = {}, parcels = {}, now = 1767200000 }
		assert(Mail.sync(state, world) == #People.list and Mail.sync(state, world) == 0)
		table.insert(state.list, { n = 9, from = "ilse", kind = "work", at = 0, ids = { "ilse_bandages" } })
		assert(#Mail.shown(state.list) == #People.list)
	end,
}
