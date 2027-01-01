--!strict
-- What people write to a player, and the page it is read on.
local harness = require("./harness")

local Mail = harness.shared("Progress/Mail")
local MailLayout = harness.shared("Progress/MailLayout")
local Parcels = harness.shared("Economy/Parcels")
local People = harness.shared("Traders/People")
local Quests = harness.shared("Progress/Quests")
local Traders = harness.shared("Traders")

local NOW = 1767200000
local count = 0
local function uid(): string
	count += 1
	return `m{count}`
end

local function world(progress: any?, parcels: any?): any
	return { progress = progress or Quests.new(), traders = {}, parcels = parcels or {}, now = NOW }
end

local function kinds(state: any, from: string): { string }
	local list = {}
	for _, letter in state.list do
		if letter.from == from then
			table.insert(list, letter.kind)
		end
	end
	return list
end

local function view(state: any, w: any, from: string?, width: number, height: number): any
	return {
		width = width,
		height = height,
		unix = NOW + 60,
		list = state.list,
		read = state.read,
		seen = 0,
		from = from,
		up = 0,
		parcels = w.parcels,
		progress = w.progress,
		traders = w.traders,
	}
end

return {
	["a new player hears from whoever has work, and once"] = harness.story(function()
		local state, w = Mail.new(), world()
		assert(Mail.sync(state, w) > 0, "nobody says hello")
		for _, letter in state.list do
			assert(letter.kind == "hello" and #letter.ids > 0)
			for _, id in letter.ids do
				assert(Quests.status(w.progress, Quests.get(id)) == "open", `{id} can't be taken`)
			end
		end
		assert(Mail.sync(state, w) == 0, "says it again")
		assert(Mail.unread(state) == #state.list and Mail.unread(state, "quartermaster") == 1)
		assert(Mail.read(state, "quartermaster") and not Mail.read(state, "quartermaster"))
		assert(Mail.unread(state, "quartermaster") == 0 and Mail.unread(state) == #state.list - 1)
	end),

	["a finished quest brings thanks and the next work"] = harness.story(function()
		local state, w = Mail.new(), world()
		Mail.sync(state, w)
		w.progress.quests.qm_first = { counts = { 3 }, done = true }
		w.progress.xp += 500
		Mail.sync(state, w)
		local got = kinds(state, "quartermaster")
		assert(table.concat(got, " ") == "hello thanks work", table.concat(got, " "))
		assert(Mail.sync(state, w) == 0)
	end),

	["an old save isn't flooded with what was long ago"] = harness.story(function()
		local state, w = Mail.new(), world()
		for _, id in { "qm_first", "qm_return", "ilse_bandages" } do
			w.progress.quests[id] = { counts = {}, done = true }
		end
		w.progress.xp = 20000
		Mail.sync(state, w)
		for _, letter in state.list do
			assert(letter.kind == "work", letter.kind)
		end
		assert(#state.list <= #People.list)
	end),

	["a trader who trusts you more says so"] = function()
		local state, w = Mail.new(), world()
		w.progress.xp = 200000
		Mail.sync(state, w)
		w.traders.ilse = { rep = 5000, traded = 5000000, restock = 0, bought = {} }
		Mail.sync(state, w)
		local last = kinds(state, "ilse")
		assert(last[#last] == "shelf", "nothing about the shelf")
		assert(Mail.sync(state, w) == 0)
	end,

	["insured gear can be collected from its letter"] = function()
		local items = { Traders.make("ar556_sentry", uid), Traders.make("pack_assault", uid) }
		local parcel = Parcels.new("insurance", items, NOW + 7200, "p1")
		local state, w = Mail.new(), world(nil, { parcel })
		Mail.sync(state, w)
		assert(kinds(state, "insurance")[1] == "parcel" and Mail.sync(state, w) == 0)
		local function find(name: string): any
			local out = MailLayout.solve(view(state, w, "insurance", 1920, 1080))
			for _, e in out.sheet do
				if e.action and e.action.name == name then
					return e.action.arg
				end
			end
			return nil
		end
		assert(find("collect") == nil, "it isn't here yet")
		parcel.at = NOW
		assert(find("collect") == "p1", "can't be collected")
		table.clear(w.parcels)
		assert(find("collect") == nil and Mail.sync(state, w) == 0)
	end,

	["old letters go, and nobody crowds out the others"] = function()
		local state = Mail.new()
		Mail.sync(state, world())
		for i = 1, 200 do
			Mail.add(state, { from = "market", kind = "sold", at = NOW, count = i, things = {} })
		end
		assert(#kinds(state, "market") == 20 and #kinds(state, "quartermaster") == 1)
		assert(state.list[#state.list].count == 200, "the newest is gone")
	end,

	["every letter has words, and all of it stays on the page"] = function()
		local state, w = Mail.new(), world()
		Mail.sync(state, w)
		for _, quest in Quests.list do
			assert(quest.thanks, `nobody says anything after {quest.name}`)
			w.progress.quests[quest.id] = { counts = {}, done = true }
			w.progress.xp += 3000
			Mail.sync(state, w)
		end
		Mail.add(state, { from = "insurance", kind = "taken", at = NOW, count = 2 })
		Mail.add(
			state,
			{ from = "market", kind = "sold", at = NOW, count = 5, things = { { id = "marks" } } }
		)
		for _, from in { "drifter", "stash", "market" } do
			Mail.add(state, { from = from, kind = "parcel", at = NOW, parcel = "x", till = NOW, things = {} })
		end
		for _, letter in state.list do
			local title, text = MailLayout.words(letter)
			assert(#title > 0 and #text > 0)
		end
		for _, size in { { 1920, 1080 }, { 1920, 941 }, { 1280, 720 }, { 2560, 1080 } } do
			for _, letter in MailLayout.senders(state.list) do
				local out = MailLayout.solve(view(state, w, letter.from, size[1], size[2]))
				for _, e in out.sheet do
					assert(e.x >= -1 and e.x + e.w <= size[1] + 1, `{e.text} sticks out`)
					if not e.cut then
						assert(e.y + e.h <= size[2] + 1, `{e.text} is too low`)
					end
				end
			end
		end
		MailLayout.solve(view(Mail.new(), w, nil, 1920, 1080))
	end,
	["a first letter shows what they sell, a new level what came with it"] = function()
		local state, w = Mail.new(), world()
		Mail.add(state, { from = "tinker", kind = "hello", at = NOW })
		Mail.add(state, { from = "tinker", kind = "shelf", at = NOW, count = 2 })
		local shown = {}
		for _, e in MailLayout.solve(view(state, w, "tinker", 1920, 1080)).sheet do
			if e.picture then
				shown[e.picture] = true
			end
		end
		for level = 1, 3 do -- the third stands beside them, in its own place
			local goods = harness.shared("Traders/PeopleLayout").from("tinker", level)
			assert(#goods > 0 and (level == 3 or shown[goods[1]]), `nothing of level {level}`)
		end
	end,
}
