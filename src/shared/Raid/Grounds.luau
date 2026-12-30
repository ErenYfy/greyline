--!strict
-- Where one can go: the places of the valley (Map/Valley). One of them is built,
-- the others are named in the plan and can't be entered yet. When one opens, give
-- it `open`, `danger` and `people` here and its paper map in Map/Charts.
local Charts = require("../Map/Charts")
local Rules = require("./Rules")
local Story = require("./Story")

export type Ground = {
	id: string, -- and of its chart
	name: string,
	x: number, -- of its pin, in studs of the valley
	z: number,
	side: "left" | "right" | "up" | "down", -- where its name stands from there
	about: string,
	open: boolean?,
	danger: number?, -- 1 to 3
	people: string?, -- who one meets
}

local Grounds = {}

Grounds.TOWN = "Halvard"
Grounds.DANGER = { "Low", "Medium", "High" }

Grounds.list = {
	{
		id = "station_street",
		name = "Station Street",
		x = -92,
		z = -90,
		side = "left",
		about = "Miners' homes, a market and a garage. Number 9 is open on every floor, most other doors are locked.",
		open = true,
		danger = 2,
		people = "Miners who stayed",
	},
	{
		id = "old_town",
		name = "Old Town",
		x = -60,
		z = 150,
		side = "down",
		about = "The square with its church and the town hall.",
	},
	{
		id = "station",
		name = "Station",
		x = 75,
		z = -318,
		side = "up",
		about = "The railway takes the ore out of the valley.",
	},
	{
		id = "flats",
		name = "Workers' Flats",
		x = 512,
		z = 190,
		side = "down",
		about = "Three blocks around a yard, built for the miners.",
	},
	{ id = "mine", name = "The Mine", x = 960, z = 40, side = "right", about = "It fed the whole valley." },
	{
		id = "sawmill",
		name = "Sawmill and Weir",
		x = -1100,
		z = 30,
		side = "up",
		about = "It cuts the wood for the tunnels of the mine.",
	},
	{
		id = "roadblock",
		name = "Army Roadblock",
		x = -1620,
		z = -40,
		side = "up",
		about = "There is one road out, and the army closed it.",
	},
	{
		id = "clinic",
		name = "Clinic",
		x = -500,
		z = -940,
		side = "up",
		about = "Up in the clean air, for the lungs of the miners.",
	},
	{ id = "farm", name = "Hill Farm", x = -600, z = 875, side = "down", about = "Fields above the river." },
	{
		id = "cottages",
		name = "Miners' Cottages",
		x = 700,
		z = 842,
		side = "down",
		about = "Small houses on the quiet side of the river.",
	},
	{
		id = "petrol",
		name = "Petrol Station",
		x = -625,
		z = 55,
		side = "down",
		about = "The last one before the army's roadblock.",
	},
	{
		id = "mast",
		name = "Radio Mast",
		x = 588,
		z = -1219,
		side = "right",
		about = "The highest point of the valley.",
	},
} :: { Ground }

-- Where raids go now. src/first has its name too.
Grounds.NOW = "station_street"

function Grounds.get(id: unknown): Ground?
	for _, ground in Grounds.list do
		if ground.id == id then
			return ground
		end
	end
	return nil
end

-- What the map one is on is called, by its chart (Map/Charts).
function Grounds.called(chart: unknown): string
	local ground = Grounds.get(chart) or Grounds.get(Grounds.NOW) :: Ground
	return ground.name
end

export type Fact = { name: string, value: string }

-- What one should know before going in.
function Grounds.facts(ground: Ground): { Fact }
	local list: { Fact } = {}
	local chart = Charts.get(ground.id)
	if chart then
		local wide, deep = chart.to.x - chart.from.x, chart.to.z - chart.from.z
		local metres = `{math.floor(wide / Story.METRE + 0.5)} × {math.floor(deep / Story.METRE + 0.5)} m`
		table.insert(list, { name = "Size", value = metres })
	end
	table.insert(list, { name = "Players", value = `Up to {Rules.PLAYERS}` })
	table.insert(list, { name = "Time inside", value = `{Rules.LENGTH // 60} min` })
	if ground.people then
		table.insert(list, { name = "Who is there", value = ground.people })
	end
	if chart then
		local ways = {}
		for _, way in chart.ways do
			table.insert(ways, way.name)
		end
		table.insert(
			list,
			{ name = if #ways == 1 then "Way out" else "Ways out", value = table.concat(ways, ", ") }
		)
	end
	return list
end

return Grounds
