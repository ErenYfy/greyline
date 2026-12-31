--!strict
local harness = require("./harness")
local Charts = harness.shared("Map/Charts")
local Here = harness.shared("Map/Here")
local MapPiece = harness.shared("Menu/MapPiece")
local QuestLayout = harness.shared("Progress/QuestLayout")
local Quests = harness.shared("Progress/Quests")

local chart = Charts.get("station_street")

-- The town as it is put together from its three parts.
local TOWN: { [string]: any } = {
	Places = "station_street,miners_flats,station",
	At_station_street = harness.CFrame.new(0, -9.81, 373) * harness.CFrame.Angles(0, math.pi / 2, 0),
	At_miners_flats = harness.CFrame.new(290, -15, 0),
}

local function town(run: () -> ())
	Here.set(function(attribute)
		return TOWN[attribute]
	end)
	local ok, why = pcall(run)
	Here.set(function()
		return nil
	end)
	assert(ok, why)
end

local function led(id: string): { any }
	return QuestLayout.marks(Quests.new(), Quests.get(id), chart)
end

return {
	["a quest leads to its house on the map, and nowhere once that is done"] = function()
		town(function()
			for id, name in { broker_till = "Dagmar's Market", broker_fire = "Burnt House" } do
				local marks = led(id)
				assert(#marks == 1, `{id}: {#marks}`)
				local mark, found = marks[1], false
				for _, house in chart.houses do
					local at = house.at
					if mark.x > at[1] and mark.x < at[3] and mark.z > at[2] and mark.z < at[4] then
						for _, words in chart.words do
							if words.text == name then
								found = math.abs(words.z - mark.z) < 20 and math.abs(words.x - mark.x) < 80
							end
						end
					end
				end
				assert(found, `{id} is at {mark.x} {mark.z}`)
			end
			local progress = Quests.new()
			progress.quests.broker_fire = { counts = { 1, 0 } }
			assert(#QuestLayout.marks(progress, Quests.get("broker_fire"), chart) == 0)
		end)
	end,

	["the piece stays in its box, with every ring on it"] = function()
		town(function()
			local with, without = 0, 0
			for _, quest in Quests.list do
				local marks = QuestLayout.marks(Quests.new(), quest, chart)
				if #marks == 0 then
					without += 1
					continue
				end
				with += 1
				for _, box in
					{
						{ x = 1100, y = 700, w = 740, h = 420, s = 1 },
						{ x = 600, y = 500, w = 390, h = 80, s = 0.53 },
					}
				do
					local sheet = MapPiece.build(chart, marks, box)
					local rings = 0
					for _, e in sheet do
						-- Turned ones are measured across.
						local turn = math.rad(e.turn or 0)
						local w = math.abs(e.w * math.cos(turn)) + math.abs(e.h * math.sin(turn))
						local h = math.abs(e.w * math.sin(turn)) + math.abs(e.h * math.cos(turn))
						local x, y = e.x + e.w / 2, e.y + e.h / 2
						local over = math.max(
							box.x - x + w / 2,
							x + w / 2 - box.x - box.w,
							box.y - y + h / 2,
							y + h / 2 - box.y - box.h
						)
						assert(over < 9, `{quest.id}: {e.text or "a line"} sticks out by {over}`)
						rings += if e.line and e.line[1] == 172 then 1 else 0
					end
					assert(rings >= #marks, `{quest.id}: {rings} rings`)
				end
			end
			assert(with > 50 and without > 5, `{with} {without}`)
		end)
	end,

	["on the page it takes the free room, and without a map comes what is next"] = harness.story(function()
		town(function()
			for _, size in { { 1920, 1080 }, { 1024, 768 }, { 2560, 1080 } } do
				local progress = Quests.new()
				progress.xp = 60000
				progress.quests.broker_deposit = { counts = {}, done = true }
				local view: any = {
					width = size[1],
					height = size[2],
					unix = 1_798_113_600,
					progress = progress,
					chart = chart,
					filter = "all",
					chosen = "broker_fire",
					scroll = 0,
					news = {},
				}
				local function heading(text: string): any
					for _, e in (QuestLayout.solve(view)) do
						assert(e.x + e.w <= size[1] + 1 or e.x == 0, `{e.text} is off the screen`)
						if e.text == text then
							return e
						end
					end
					return nil
				end
				local on, accept = heading("On the map"), heading("Accept")
				assert(on, `{size[1]}: no map`)
				assert(accept and on.y < accept.y, `{size[1]}: not to be taken`)
				view.chart = nil
				view.chosen = "broker_till"
				assert(heading("On the map") == nil and heading("Opens after it"), `{size[1]}: nothing next`)
			end
		end)
	end),
}
