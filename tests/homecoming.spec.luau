--!strict
-- The table by the main door after a raid: what was brought lies on it, side by side
-- and only for show; after a lost raid it is bare.
local harness = require("./harness")

local Homecoming = harness.shared("Hideout/Homecoming")
local Record = harness.shared("Progress/Record")
local Sizes = harness.shared("View/Sizes")

local function raid(outcome: string, things: { any }?): any
	return { outcome = outcome, time = 600, kills = 1, found = 5000, things = things }
end

local function haul(ids: { string }): { any }
	local list = {}
	for _, id in ids do
		table.insert(list, { id = id, count = 1, worth = 100 })
	end
	return list
end

return {
	["nothing lies in another thing or over the edge"] = function()
		local ids = {}
		for id in Sizes do
			table.insert(ids, id)
		end
		table.sort(ids)
		for first = 1, #ids, 3 do
			local some = {}
			for i = 0, 7 do
				table.insert(some, ids[(first + i * 37) % #ids + 1])
			end
			local things = Homecoming.keep(haul(some))
			assert(things == nil or #things <= Homecoming.MOST)
			local shown = Homecoming.of(raid("extracted", things), nil)
			assert(things == nil or #shown.items > 0, "something of it lies there")
			local board
			for _, piece in shown.part.main.pieces do
				board = if piece.kind == "box" then piece else board
			end
			for i, a in shown.items do
				local sa = Sizes[a.id]
				assert(
					math.abs(a.at.X - board.at[1]) + sa[1] / 2 <= board.size[1] / 2 + 0.01,
					`{a.id} sticks out`
				)
				for j = i + 1, #shown.items do
					local b = shown.items[j]
					local sb = Sizes[b.id]
					assert(
						math.abs(a.at.X - b.at.X) >= (sa[1] + sb[1]) / 2 - 0.01
							or math.abs(a.at.Z - b.at.Z) >= 0.5 and math.max(sa[3], sb[3]) <= 1.35,
						`{a.id} lies in {b.id}`
					)
				end
			end
		end
	end,

	["a lost raid leaves a candle and nothing else"] = function()
		for _, outcome in { "died", "missing" } do
			local shown = Homecoming.of(raid(outcome), "daypack")
			assert(#shown.items == 0 and shown.look == "lost")
		end
		local first = Homecoming.of(nil, "daypack")
		assert(#first.items == 0 and first.look ~= "lost", "nobody has been out yet")
		assert(#Homecoming.of(raid("extracted"), "daypack").items == 1, "the backpack stands there")
	end,

	["only the newest raid keeps its things"] = function()
		local state = Record.new()
		for _ = 1, 3 do
			Record.raid(state, raid("extracted", { { id = "ar556_sentry" } }))
		end
		assert(state.last[1].things and not state.last[2].things and not state.last[3].things)
	end,
}
