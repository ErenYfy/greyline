--!strict
-- The steps into a raid (Raid/GoLayout): what each asks, and what it warns of.
local harness = require("./harness")
local Going = harness.shared("Raid/Going")
local GoLayout = harness.shared("Raid/GoLayout")
local Grounds = harness.shared("Raid/Grounds")
local Inventory = harness.shared("Inventory")
local Kit = harness.shared("Inventory/Kit")
local Look = harness.shared("Menu/Look")
local Packed = harness.shared("Raid/Packed")
local Rules = harness.shared("Raid/Rules")
local Sheet = harness.shared("Menu/Sheet")
local Valley = harness.shared("Map/Valley")
local ValleySheet = harness.shared("Menu/ValleySheet")

local SIZES = { { 1920, 941 }, { 1280, 720 }, { 1024, 768 }, { 3840, 2160 } }

local uids = 0
local function newUid(): string
	uids += 1
	return `u{uids}`
end

local function soldier(): any
	local person = Inventory.new("@person", newUid())
	Kit.give(person, Inventory.new("@stash", newUid()), newUid)
	return person
end

local function lobby(): any
	return {
		me = 1,
		leader = 1,
		squad = {
			{ id = 1, name = "Me", ready = false, away = false },
			{ id = 2, name = "Mate", ready = true, away = false },
			{ id = 3, name = "A_Name_Of_Twenty_Let", ready = false, away = true },
		},
		invites = { { id = 7, name = "Seven" } },
		others = { { id = 8, name = "Eight", asked = true }, { id = 9, name = "Nine", asked = false } },
	}
end

local function screen(more: { [string]: any }): any
	local made: any = {
		width = 1920,
		height = 941,
		now = 1_798_646_000,
		loaded = true,
		name = "Me",
		xp = 500,
		late = false,
		notes = {},
		money = 9000,
		person = soldier(),
	}
	for key, value in more do
		made[key] = value
	end
	return made
end

local function said(sheet: any): string
	local words = {}
	for _, e in sheet do
		if e.text then
			table.insert(words, e.text)
		end
	end
	return table.concat(words, " | ")
end

local function acts(sheet: any, name: string, arg: any?): boolean
	for _, e in sheet do
		if e.action and e.action.name == name and (arg == nil or e.action.arg == arg) then
			return true
		end
	end
	return false
end

-- The room the letters really take, wherever they stand in their box.
local function letters(e: any): (number, number, number, number)
	local w = Look.width(e.text, e.size, 1) * 0.9
	local x = if e.align == "right"
		then e.x + e.w - w
		elseif e.align == "middle" then e.x + (e.w - w) / 2
		else e.x
	return x, e.y, w, math.min(e.h, e.size)
end

return {
	["a practice raid says on every page that nothing counts"] = function()
		local told = lobby()
		told.squad, told.practice = { told.squad[1] }, true
		local plain = lobby()
		plain.squad = { plain.squad[1] }
		local off = said(GoLayout.solve(plain, screen({ step = "where" })))
		assert(string.find(off, "Practice raid") and string.find(off, `Up to {Rules.PLAYERS}`))
		local on = GoLayout.solve(told, screen({ step = "where" }))
		assert(string.find(said(on), "Only you") and acts(on, "practice", false))
		local last = said(GoLayout.solve(told, screen({ step = "ready" })))
		assert(not acts(GoLayout.solve(told, screen({ step = "who" })), "step", "ready"), "the first time")
		local first = GoLayout.solve(told, screen({ step = "who", knows = true }))
		assert(acts(first, "step", "ready") and acts(first, "step", "where"))
		local card =
			harness.shared("Progress/Card").of(2, "Mika", nil, harness.shared("Progress/Quests").new())
		local seen = GoLayout.solve(told, screen({ step = "ready", card = card }))
		assert(acts(seen, "look", 2) and string.find(said(seen), "Most kills in a raid"))
		local fill = { open = 3, rounds = 74, lacks = 0, bought = 38, price = 3420 }
		local half = GoLayout.solve(told, screen({ step = "ready", refill = fill }))
		assert(string.find(said(half), "3 magazines aren't full") and acts(half, "fill"))
		local same = { worn = false, lacking = {}, marks = {}, buys = {}, price = 4000, never = {} }
		half = GoLayout.solve(told, screen({ step = "ready", again = same }))
		assert(string.find(said(half), "Same gear as last raid") and acts(half, "again"))
		local bare =
			{ uid = "bare", id = "@person", parts = { primary = { uid = "gun", id = "ar556_sentry" } } }
		half = GoLayout.solve(told, screen({ step = "ready", person = bare, fixes = { care = 2500 } }))
		assert(acts(half, "care") and not acts(half, "spare"))
		local hit = { count = 2, worst = "vest_soft", left = 0.38, price = 4000 }
		half = GoLayout.solve(told, screen({ step = "ready", refill = fill, damage = hit }))
		assert(string.find(said(half), "2 things are damaged") and acts(half, "mend") and acts(half, "fill"))
		fill.price = 9001
		assert(
			not acts(GoLayout.solve(told, screen({ step = "ready", refill = fill })), "fill"),
			"not enough money"
		)
		assert(string.find(last, "nothing counts") and not string.find(last, "insured"))
		-- Waiting: who else comes, and since when it goes on.
		local function waits(more: any): string
			local queued = lobby()
			queued.squad, queued.practice = { queued.squad[1] }, more.practice
			queued.queue =
				{ leavesAt = 1_798_646_000 + more.left, players = more.players, going = false, late = false }
			queued.queue.running = more.running
			return said(GoLayout.solve(queued, screen({ step = "ready" })))
		end
		assert(string.find(waits({ left = 20, players = 1 }), "Nobody else yet"))
		assert(string.find(waits({ left = 20, players = 2 }), `2 of {Rules.PLAYERS}`))
		assert(string.find(waits({ left = 6, players = 1, practice = true }), "Nobody else comes"))
		local after = waits({ left = -130, players = 3, running = true })
		assert(string.find(after, "2:10") and string.find(after, "has begun"))
		-- A drifter has nothing to lose: no tick, and a real raid.
		told.drifter = { readyAt = 0, standing = 0 }
		local drifts = GoLayout.solve(told, screen({ step = "where", drifts = true }))
		assert(not acts(drifts, "practice") and not string.find(said(drifts), "Practice"))
	end,
	["no words lie on others and everything can be clicked"] = function()
		local alone = lobby()
		alone.squad = { alone.squad[1] }
		alone.drifter = { standing = 1, readyAt = 0 }
		local led = lobby()
		led.leader = 2
		local queued = lobby()
		queued.queue = { leavesAt = 1_798_646_037, players = 6, going = false, late = false }
		local cases = {
			{ alone, { step = "who" } },
			{ alone, { step = "who", drifts = true } },
			{ lobby(), { step = "who" } },
			{ lobby(), { step = "where" } },
			{ lobby(), { step = "where", place = "clinic" } },
			{ lobby(), { step = "ready" } },
			{ alone, { step = "ready", drifts = true } },
			{ lobby(), { step = "ready", person = Inventory.new("@person", "p") } },
			{ led, { step = "who" } },
			{ queued, { step = "ready" } },
		}
		for _, size in SIZES do
			for i, case in cases do
				local view = screen(case[2])
				view.width, view.height = size[1], size[2]
				local sheet = GoLayout.solve(case[1], view)
				local texts = {}
				for _, e in sheet do
					local where = `case {i} at {size[1]}: {e.text}`
					if e.action then
						assert(Sheet.at(sheet, e.x + e.w / 2, e.y + e.h / 2) == e.action, where)
					end
					-- The map writes on itself; its names have a spec of their own.
					if e.text and not (e.action and e.action.name == "place") then
						local x, y, w, h = letters(e)
						assert(x >= 0 and x + w <= size[1] and y + h <= size[2], where)
						for _, other in texts do
							local ox, oy, ow, oh = letters(other)
							local apart = x >= ox + ow or ox >= x + w or y >= oy + oh or oy >= y + h
							assert(apart, `{where} lies on {other.text}`)
						end
						table.insert(texts, e)
					end
				end
			end
		end
	end,
	["the names on the map keep off each other and on the paper"] = function()
		for _, size in SIZES do
			local view = screen({ step = "where" })
			view.width, view.height = size[1], size[2]
			local names = {}
			for _, e in GoLayout.solve(lobby(), view) do
				if e.action and e.action.name == "place" then
					for _, other in names do
						local apart = e.x >= other.x + other.w
							or other.x >= e.x + e.w
							or e.y >= other.y + other.h
							or other.y >= e.y + e.h
						assert(apart, `{e.text} lies on {other.text} at {size[1]}`)
					end
					table.insert(names, e)
				end
			end
			assert(#names == #Grounds.list)
		end
		for _, ground in Grounds.list do
			assert(ground.x > Valley.from.x and ground.x < Valley.to.x, ground.id)
			assert(ground.z > Valley.from.z and ground.z < Valley.to.z, ground.id)
		end
	end,
	["the map of the valley is drawn with few pieces, none beside the paper"] = function()
		local input: any =
			{ x = 40, y = 60, w = 800, h = 540, s = 2 / 3, picked = "clinic", action = "place" }
		local sheet = ValleySheet.build(input)
		assert(#sheet < 500, `{#sheet} pieces are too many`)
		for _, e in sheet do
			local x, y = e.x + e.w / 2, e.y + e.h / 2
			assert(x > 40 and x < 846 and y > 60 and y < 606, "something lies beside the paper")
			-- What isn't turned doesn't even reach over its edge.
			assert(e.turn or e.x >= 40 and e.x + e.w <= 846, "something reaches over the paper")
		end
	end,
	["only an open place can be gone to"] = function()
		assert(Grounds.get(Grounds.NOW).open)
		local open = GoLayout.solve(lobby(), screen({ step = "where" }))
		assert(acts(open, "step", "ready"))
		local closed = GoLayout.solve(lobby(), screen({ step = "where", place = "clinic" }))
		assert(not acts(closed, "step", "ready") and string.find(said(closed), "CLOSED", 1, true))
		assert(Grounds.called("nowhere") == Grounds.get(Grounds.NOW).name)
	end,
	["who doesn't lead is asked nothing and only says they are ready"] = function()
		local led = lobby()
		led.leader = 2
		for _, step in { "who", "where", "ready" } do
			local view = screen({ step = step })
			assert(Going.step(led, view) == "ready")
			local sheet = GoLayout.solve(led, view)
			assert(acts(sheet, "ready") and not acts(sheet, "start") and not acts(sheet, "place"))
		end
	end,
	["only somebody alone goes as a drifter"] = function()
		local view = lobby()
		view.drifter = { standing = 1, readyAt = 0 }
		assert(not Going.drifts(view, screen({ drifts = true })))
		view.squad = { view.squad[1] }
		assert(Going.drifts(view, screen({ drifts = true })))
		local sheet = GoLayout.solve(view, screen({ step = "ready", drifts = true }))
		assert(acts(sheet, "drift") and not acts(sheet, "start"))
	end,
	["it says what is missing"] = function()
		local function lacks(person: any): string
			local all = {}
			for _, lack in Packed.of(person).lacks do
				table.insert(all, if lack.bad then `!{lack.text}` else lack.text)
			end
			return table.concat(all, " | ")
		end
		local bare = Inventory.new("@person", "p")
		assert(string.find(lacks(bare), "!No gun", 1, true) and Packed.worth(bare) == 0)
		local person = soldier()
		assert(not string.find(lacks(person), "!", 1, true), lacks(person))
		assert(Packed.worth(person) == 0, "the start gear is a gift")
		person.parts.primary.parts.magazine = nil
		person.parts.primary.chamber = nil
		assert(string.find(lacks(person), "!No rounds in your gun", 1, true), lacks(person))
		assert(Packed.of(person).rows[1].value == "No magazine")
	end,
}
