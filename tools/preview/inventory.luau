--!strict
-- Draws the inventory screen without Studio, from the same layout and colours
-- the game uses: lune run tools/preview/inventory <out.html> [width] [height]
-- Open the file in any browser. Bags and gear are made up for the picture.
local fs = require("@lune/fs")
local process = require("@lune/process")
local harness = require("../../tests/harness")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Layout = harness.shared("Menu/InventoryLayout")
local Style = harness.shared("Menu/Style")

local extra: { [string]: any } = {}
local realGet = Items.get
Items.get = function(id: string)
	return realGet(id) or extra[id]
end
local function make(id: string, short: string, size: { number }, more: { [string]: any })
	more.id, more.name, more.short = id, short, short
	more.size = { w = size[1], h = size[2] }
	more.slots, more.stack = more.slots or {}, more.stack or 1
	more.weight, more.price = more.weight or 1, 100
	extra[id] = more
end
local pouch, wide = { w = 1, h = 2 }, { w = 2, h = 2 }
make("p_rig", "AK-5 rig", { 3, 3 }, { slots = { "rig" }, grids = { pouch, pouch, pouch, pouch, wide } })
make("p_pack", "Trizip", { 4, 5 }, { slots = { "backpack" }, grids = { { w = 5, h = 6 } } })
make("p_helmet", "Warden", { 2, 2 }, {
	slots = { "helmet" },
	armor = { class = 4, durability = 30, zones = { "head" } },
})
make("p_vest", "OP6", { 3, 3 }, {
	slots = { "armor" },
	armor = { class = 4, durability = 60, zones = { "thorax" } },
})
make("p_ifak", "IFAK", { 1, 1 }, { medical = { time = 3, uses = 5, fixes = {} } })
make("p_can", "Ration can", { 1, 1 }, { food = { energy = 40, water = 0, time = 4 } })
make("p_drill", "Drill", { 2, 2 }, {})

local made = 0
local function new(id: string, count: number?): any
	made += 1
	local item = Inventory.new(id, `p{made}`)
	item.count = count or item.count
	return item
end
local function mag(rounds: number): any
	local item = new("mag_ar556_30")
	item.rounds = table.create(rounds, "ammo_556_fmj")
	return item
end
local function found(item: any): any
	item.found = true
	return item
end

local me, body, crate = new("@person"), new("@person"), new("@crate")
local rifle, theirs = new("ar556_sentry"), new("ar556_sentry")
rifle.parts, rifle.chamber = { magazine = mag(29) }, "ammo_556_fmj"
theirs.parts = { magazine = mag(12) }
me.parts = {
	primary = rifle,
	rig = new("p_rig"),
	backpack = new("p_pack"),
	helmet = new("p_helmet"),
	armor = new("p_vest"),
}
for _, item in { mag(30), mag(30), mag(17) } do
	Inventory.add(me.parts.rig, item)
end
Inventory.add(me, new("p_ifak"))
for _, item in
	{ found(new("p_drill")), new("ammo_556_fmj", 60), found(new("p_can")), found(new("ammo_556_fmj", 23)) }
do
	Inventory.add(me.parts.backpack, item)
end
body.parts = { primary = theirs, rig = new("p_rig"), helmet = new("p_helmet") }
Inventory.add(body.parts.rig, mag(30))
Inventory.add(body, found(new("ammo_556_fmj", 34)))
for _, item in { mag(8), new("p_can"), new("p_ifak"), new("ammo_556_fmj", 41) } do
	Inventory.add(crate, found(item))
end

local width, height = tonumber(process.args[2]) or 1920, tonumber(process.args[3]) or 1080
local layout =
	Layout.solve({ width = width, height = height, person = me, others = { crate, body }, scroll = {} })

local out: { string } = {}
local function css(c: any): string
	return `rgb({c[1]},{c[2]},{c[3]})`
end
local function box(x: number, y: number, w: number, h: number, style: string, inner: string?)
	table.insert(
		out,
		`<div style="left:{x}px;top:{y}px;width:{w}px;height:{h}px;{style}">{inner or ""}</div>`
	)
end
local function line(text: string, size: number, colour: any, place: string): string
	return `<p style="font-size:{size}px;color:{css(colour)};{place}">{text}</p>`
end

box(0, 0, width, height, `background:{css(Style.back)}`)
for name, column in layout.columns do
	table.insert(
		out,
		`<section style="left:{column.x}px;top:{column.y}px;width:{column.w}px;height:{column.h}px">`
	)
	for _, zone in layout.zones do
		if zone.column == name then
			local size = math.max(9, math.floor(11 * layout.scale))
			local label = if zone.label
				then line(zone.label, size, Style.dim, "width:100%;text-align:center;top:42%")
				else ""
			local lines = if zone.slot
				then ""
				else `background-size:{layout.cell}px {layout.cell}px;background-image:linear-gradient(to right,{css(
					Style.line
				)} 1px,transparent 1px),linear-gradient(to bottom,{css(Style.line)} 1px,transparent 1px);`
			box(
				zone.x - column.x,
				zone.y - column.y,
				zone.w,
				zone.h,
				`background-color:{css(Style.cell)};outline:1px solid {css(Style.line)};{lines}`,
				label
			)
		end
	end
	for _, tile in layout.tiles do
		if tile.column == name then
			local size = math.max(9, math.floor(12 * layout.scale))
			box(
				tile.x - column.x + 1,
				tile.y - column.y + 1,
				tile.w - 2,
				tile.h - 2,
				`background:{css(Style.sorts[tile.sort])};outline:1px solid {css(Style.line)}`,
				line(tile.name, size, Style.text, "left:4px;top:2px")
					.. line(tile.note, size, Style.dim, "right:4px;bottom:2px")
					.. (if tile.found then line("✓", size, Style.accent, "left:4px;bottom:2px") else "")
			)
		end
	end
	for _, text in layout.texts do
		if text.column == name and text.dim then
			box(
				text.x - column.x,
				text.y - column.y,
				text.w,
				text.size + 8,
				"",
				line(text.text, text.size, Style.dim, "left:0;top:0")
			)
		end
	end
	table.insert(out, "</section>")
end
for _, text in layout.texts do
	if not text.dim then
		box(
			text.x,
			text.y,
			text.w,
			text.size + 8,
			"",
			line(text.text, text.size, Style.text, "left:0;top:0")
				.. line(text.right or "", text.size, Style.dim, "right:0;top:0")
		)
	end
end
fs.writeFile(
	process.args[1],
	"<!doctype html><meta charset=utf-8><style>body{margin:0;overflow:hidden}section,div,p{position:absolute;box-sizing:border-box;margin:0}section{overflow:hidden}p{font:500 12px Montserrat,Arial,sans-serif;white-space:nowrap;max-width:calc(100% - 8px);overflow:hidden;text-overflow:ellipsis}</style>"
		.. table.concat(out, "\n")
)
