--!strict
-- What people write to a player: traders with new work, thanks and a better shelf,
-- the insurance about what was lost, the market about what was sold. A letter only
-- keeps what it is about; Progress/MailLayout finds the words for it. So a save
-- stays small, and a better text shows in old letters too.
local Deals = require("../Traders/Deals")
local Features = require("../Features")
local Items = require("../Items")
local Parcels = require("../Economy/Parcels")
local People = require("../Traders/People")
local Quests = require("./Quests")
local Shown = require("../Inventory/Shown")

export type Thing = { id: string, count: number?, gun: string? }

export type Kind =
	"hello" -- a trader who has work for somebody new
	| "work" -- quests that can be taken now, `ids`
	| "thanks" -- a finished one, `ids` has only that
	| "shelf" -- a trader sells more from now on, `count` is the new level
	| "parcel" -- something is on its way or here, `parcel`
	| "taken" -- insured things somebody else carried out, `count`
	| "sold" -- on the market, `things` and what they brought, `count`

export type Letter = {
	n: number, -- goes up with each one
	from: string, -- a trader, or "insurance", "market", "drifter", "stash"
	kind: Kind,
	at: number, -- Unix time
	ids: { string }?,
	count: number?,
	parcel: string?,
	due: number?, -- when the parcel is here
	till: number?, -- and until when it waits
	things: { Thing }?,
	more: number?, -- things that aren't in the list any more
}

-- Saved. The client gets `list` and `read`.
export type State = {
	n: number,
	list: { Letter }, -- the oldest first
	read: { [string]: number }, -- by who wrote: the last one that was read
	told: { [string]: boolean }, -- quests that were written about, and "+id" when they were done
	levels: { [string]: number }, -- of the traders, as they were last written about
	parcels: { [string]: boolean },
}

export type World = {
	progress: Quests.Progress,
	traders: { [string]: Deals.Record },
	parcels: { Parcels.Parcel },
	now: number,
}

local Mail = {}

local MOST = 60 -- letters kept
local EACH = 20 -- and of one sender
local THINGS = 10 -- in the list of one letter

function Mail.new(): State
	return { n = 0, list = {}, read = {}, told = {}, levels = {}, parcels = {} }
end

function Mail.unread(state: { list: { Letter }, read: { [string]: number } }, from: string?): number
	local count = 0
	for _, letter in state.list do
		if (from == nil or letter.from == from) and letter.n > (state.read[letter.from] or 0) then
			count += 1
		end
	end
	return count
end

-- Everything from this sender was seen. False when there was nothing new.
function Mail.read(state: State, from: string): boolean
	if Mail.unread(state, from) == 0 then
		return false
	end
	state.read[from] = state.n
	return true
end

function Mail.things(items: { Items.Item }): ({ Thing }, number?)
	local list: { Thing } = {}
	for i = 1, math.min(#items, THINGS) do
		local item = items[i]
		list[i] = { id = item.id, count = item.count, gun = Shown.of(item) }
	end
	return list, if #items > THINGS then #items - THINGS else nil
end

function Mail.add(state: State, letter: any)
	state.n += 1
	letter.n = state.n
	table.insert(state.list, letter :: Letter)
	-- The oldest go first, those of somebody who writes a lot before all others.
	local same = 0
	for i = #state.list, 1, -1 do
		if state.list[i].from == letter.from then
			same += 1
			if same > EACH then
				table.remove(state.list, i)
			end
		end
	end
	while #state.list > MOST do
		table.remove(state.list, 1)
	end
end

-- Without those about quests, while there are none: an older save has some.
function Mail.shown(list: { Letter }): { Letter }
	local shown: { Letter } = {}
	for _, letter in list do
		if Features.quests or (letter.kind ~= "work" and letter.kind ~= "thanks") then
			table.insert(shown, letter)
		end
	end
	return shown
end

-- Writes about what is new since the last time. Returns how many letters there are more.
function Mail.sync(state: State, world: World): number
	local before, progress = state.n, world.progress
	local first = next(state.levels) == nil
	for _, trader in People.list do
		local fresh: { string } = {}
		for _, quest in Quests.offered(trader.id :: any) do
			local status = Quests.status(progress, quest)
			if status == "done" and not state.told[`+{quest.id}`] then
				state.told[quest.id], state.told[`+{quest.id}`] = true, true
				if not first then -- not about everything from before there were letters
					Mail.add(state, { from = trader.id, kind = "thanks", at = world.now, ids = { quest.id } })
				end
			elseif status ~= "locked" and not state.told[quest.id] then
				state.told[quest.id] = true
				if status == "open" then
					table.insert(fresh, quest.id)
				end
			end
		end
		local level = Deals.level(world.traders[trader.id], progress, trader.id)
		if level > (state.levels[trader.id] or level) then
			Mail.add(state, { from = trader.id, kind = "shelf", at = world.now, count = level })
		end
		state.levels[trader.id] = math.max(level, state.levels[trader.id] or 0)
		if not Features.quests and first and progress.xp == 0 then
			Mail.add(state, { from = trader.id, kind = "hello", at = world.now })
		elseif #fresh > 0 then
			Mail.add(state, {
				from = trader.id,
				kind = if first and progress.xp == 0 then "hello" else "work",
				at = world.now,
				ids = fresh,
			})
		end
	end
	local here: { [string]: boolean } = {}
	for _, parcel in world.parcels do
		here[parcel.id] = true
		if not state.parcels[parcel.id] and #parcel.items > 0 then
			local things, more = Mail.things(parcel.items)
			Mail.add(state, {
				from = parcel.from,
				kind = "parcel",
				at = world.now,
				parcel = parcel.id,
				due = parcel.at,
				till = parcel.till,
				things = things,
				more = more,
			})
		end
	end
	state.parcels = here
	return state.n - before
end

return Mail
