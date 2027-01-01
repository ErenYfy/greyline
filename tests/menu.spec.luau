--!strict
local harness = require("./harness")
local Inventory = harness.shared("Inventory")
local Layout = harness.shared("Menu/InventoryLayout")
local InventorySheet = harness.shared("Menu/InventorySheet")
local Look = harness.shared("Menu/Look")
local Moves = harness.shared("Menu/InventoryMoves")
local Size = harness.shared("Guns/Size")
local Sheet = harness.shared("Menu/Sheet")

local made = 0
local function uid(): string
	made += 1
	return `m{made}`
end
local function new(id: string, count: number?): any
	local item = Inventory.new(id, uid())
	item.count = count or item.count
	return item
end

local function scene(): (any, any, any)
	local me, crate = new("@person"), new("@crate")
	local gun = new("ar556_sentry")
	gun.parts = { magazine = new("mag_ar556_30") }
	me.parts = { primary = gun }
	Inventory.add(me, new("ammo_556_fmj", 40))
	Inventory.add(crate, new("mag_ar556_30"))
	Inventory.add(crate, new("ammo_556_fmj", 25))
	return me, crate, { [me.uid] = me, [crate.uid] = crate }
end

local function solve(me: any, others: any, width: number?, height: number?, scroll: any): any
	return Layout.solve({
		width = width or 1920,
		height = height or 1080,
		person = me,
		others = others,
		scroll = scroll or {},
	})
end

local function tileOf(layout: any, item: any): any
	for _, tile in layout.tiles do
		if tile.item == item then
			return tile
		end
	end
	error("not on the screen")
end

local function middle(box: any): (number, number)
	return box.x + box.w / 2, box.y + box.h / 2
end

return {
	["only what changed on a screen is drawn again"] = function()
		local Sheet = harness.shared("Menu/Sheet")
		local function element(more: { [string]: any }?): any
			local e: any =
				{ x = 1, y = 2, w = 30, h = 4, fill = { 1, 2, 3 }, text = "a", action = { name = "go" } }
			for key, value in more or {} do
				e[key] = value
			end
			return e
		end
		assert(Sheet.change(element(), element()) == "none", "the same, in new tables")
		assert(Sheet.change(element(), element({ action = {}, cover = true })) == "none", "nobody sees that")
		assert(Sheet.change(element(), element({ x = 5 })) == "place")
		for key, value in { w = 31, text = "b", fill = { 1, 2, 4 }, fade = 0.5, bold = true } :: any do
			assert(Sheet.change(element(), element({ [key] = value })) == "all", key)
			assert(Sheet.change(element({ [key] = value }), element()) == "all", `{key} gone`)
		end
	end,
	["everything fits the screen at every size, and nothing overlaps"] = function()
		local me, crate = scene()
		for _, size in { { 1920, 1080 }, { 1280, 720 }, { 2560, 1440 }, { 3440, 1440 }, { 1366, 768 } } do
			local layout = solve(me, { crate }, size[1], size[2])
			for i, zone in layout.zones do
				local column = layout.columns[zone.column]
				assert(zone.x >= column.x - 1 and zone.x + zone.w <= column.x + column.w + 1, "sideways")
				assert(zone.x >= 0 and zone.x + zone.w <= size[1], "off the screen")
				for j = i + 1, #layout.zones do
					local other = layout.zones[j]
					local apart = zone.x + zone.w <= other.x
						or other.x + other.w <= zone.x
						or zone.y + zone.h <= other.y
						or other.y + other.h <= zone.y
					assert(apart, `{zone.slot or zone.grid} on {other.slot or other.grid}`)
				end
			end
			assert(layout.content.worn <= layout.columns.worn.h, `gear needs scrolling at {size[1]}`)
		end
	end,
	["a wide screen is used to both edges, and your numbers stand on nothing"] = function()
		local me, crate = scene()
		for _, size in { { 1920, 1080 }, { 1920, 941 }, { 1280, 720 }, { 3440, 1440 } } do
			local layout = solve(me, { crate }, size[1], size[2])
			local s, columns = layout.scale, layout.columns
			if size[1] == 1920 then
				assert(layout.soldier.x <= 40 * s + 1, "free space on the left")
				assert(columns.other.x + columns.other.w >= size[1] - 40 * s, "free space on the right")
			end
			assert(columns.worn.x + columns.worn.w <= columns.carried.x)
			assert(columns.carried.x + columns.carried.w <= columns.other.x)
			local stats = layout.stats
			for _, zone in layout.zones do
				assert(
					zone.column ~= "worn" or zone.y >= stats.y + stats.h or zone.y + zone.h <= stats.y,
					`the numbers are on {zone.slot}`
				)
			end
		end
	end,
	["an empty slot shows what goes there, and the stash can be put in order"] = function()
		local Items = harness.shared("Items")
		local me, stash = new("@person"), new("@stash")
		local layout = Layout.solve({
			width = 1280,
			height = 720,
			lobby = true,
			person = me,
			others = { stash },
			scroll = {},
		})
		local sheets = InventorySheet.build(layout, {
			width = 1280,
			height = 720,
			money = 5,
			meters = { InventorySheet.armor(me) },
			scroll = {},
		})
		local shapes = 0
		for _, e in sheets.columns.worn do
			if e.shape then
				shapes += 1
				assert(Items.get(e.picture), e.picture)
			end
		end
		assert(shapes == 10, `{shapes} outlines`)
		-- Packing the stash is up to the player: nothing over it does that.
		for _, e in sheets.fixed do
			local name = e.action and e.action.name
			assert(name ~= "filter" and name ~= "tidy" and name ~= "search", name)
		end
		assert(layout.columns.other.y == layout.columns.carried.y, "the stash begins at the top")
		assert(InventorySheet.armor(me).value == "None")
		me.parts = { armor = new("carrier_strake_op6") }
		assert(string.find(InventorySheet.armor(me).value, "^Class %d$"))
	end,
	["what you click is what you see"] = function()
		local me, crate = scene()
		local layout = solve(me, { crate })
		for _, tile in layout.tiles do
			assert(Layout.tileAt(layout, middle(tile)) == tile)
		end
		-- Scrolled away means it can't be clicked.
		local far = solve(me, { crate }, nil, nil, { other = 5000 })
		for _, tile in far.tiles do
			assert(tile.column ~= "other" or Layout.tileAt(far, middle(tile)) ~= tile)
		end
	end,
	["dropping an item exactly where it is lands on the same cell"] = function()
		local me, crate = scene()
		local layout = solve(me, { crate })
		for _, tile in layout.tiles do
			local x, y = middle(tile)
			local drop = Layout.dropAt(layout, tile.item, tile.turned, x, y)
			local place = Inventory.find(if tile.root == me.uid then me else crate, tile.item.uid)
			if place.grid then
				local placed = place.holder.grids[place.grid][place.index]
				assert(drop.target.x == placed.x and drop.target.y == placed.y)
			else
				assert(drop.target.slot == place.slot)
			end
		end
	end,
	["everything you have is drawn once, at any screen size"] = function()
		local me, crate = scene()
		local kit = new("surgery_kit")
		assert(Inventory.put(me, kit, { holder = me.uid, slot = "special1" }) == nil)
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 1280, 1024 }, { 2560, 1080 } } do
			local layout = solve(me, { crate }, size[1], size[2])
			local sheets = InventorySheet.build(layout, {
				width = size[1],
				height = size[2],
				money = if size[1] == 1920 then 500 else nil,
				meters = {},
				scroll = {},
			})
			for name, column in layout.columns do
				assert(column.x >= 0 and column.x + column.w <= size[1], `{name} is off the screen`)
				local pictures = {}
				for _, e in sheets.columns[name] do
					if e.picture and (e.fade or 0) == 0 then
						pictures[e.picture] = (pictures[e.picture] or 0) + 1
					end
				end
				for _, tile in layout.tiles do
					if tile.column == name and tile.y < column.y + column.h then
						local id = tile.item.id
						assert((pictures[id] or 0) > 0, `{id} is missing`)
						pictures[id] -= 1
					end
				end
				for id, left in pictures do
					assert(left == 0, `{id} is drawn too often`)
				end
			end
		end
	end,
	["your health stands beside you, never on you, and a click treats the part"] = function()
		local Body = harness.shared("Health/Body")
		local HealthSheet = harness.shared("Menu/HealthSheet")
		local Sheet = harness.shared("Menu/Sheet")
		local Treat = harness.shared("Health/Treat")
		local Zones = harness.shared("Health/Zones")
		local Zoom = harness.shared("Menu/Zoom")
		local me = scene()
		for _, size in { { 1920, 1080 }, { 1920, 941 }, { 1280, 720 }, { 1024, 768 }, { 3440, 1440 } } do
			local s = Zoom.scale(size[1], size[2])
			local layout = Layout.solve({
				width = size[1],
				height = size[2],
				scale = s,
				health = true,
				person = me,
				others = {},
				scroll = {},
			})
			assert(#layout.zones == 0, "no slots on this page")
			local column, other = layout.columns.worn, layout.columns.other
			assert(column.x >= 0 and other.x + other.w <= size[1] and column.x + column.w <= other.x)
			local body = Body.new()
			for _, part in body.parts do -- as bad as it gets
				part.heavy, part.light, part.broken, part.fresh, part.hp = true, true, true, 100, 1
			end
			body.parts.stomach = Body.new().parts.stomach
			local input: any = { w = column.w, h = column.h, s = s, body = body, now = 0 }
			local at, cards = HealthSheet.places(column.w, column.h, s), HealthSheet.cards(input)
			local sheet = HealthSheet.build(input)
			assert(#cards == #Zones.list)
			local half = (at.bottom - at.top) * 0.38
			for i, card in cards do
				assert(card.x >= at.x and card.x + card.w <= column.w, card.zone)
				assert(card.y > 60 * s and card.y + card.h <= layout.stats.y - column.y, card.zone)
				assert(
					card.x + card.w <= at.middle - half or card.x >= at.middle + half,
					`{card.zone} hides the soldier`
				)
				for j = i + 1, #cards do
					local two = cards[j]
					assert(two.x ~= card.x or two.y >= card.y + card.h, `{two.zone} on {card.zone}`)
				end
				local x, y = card.x + card.w / 2, card.y + card.h / 2
				assert(HealthSheet.at(input, x, y) == card.zone)
				local action = Sheet.at(sheet, x, y)
				assert(if card.zone == "stomach" then action == nil else action.arg == card.zone)
			end
		end
		-- What closes the leg does nothing for the head.
		local body = Body.new()
		body.parts.leftLeg.heavy, body.parts.head.hp = true, 20
		local strap =
			{ medical = harness.shared("Items").get("tourniquet").medical, item = new("tourniquet") }
		assert(Treat.pick(body, { strap }, "leftLeg") == strap and Treat.pick(body, { strap }, "head") == nil)
		-- At home it says what the last raid left, and what it costs.
		local input: any = { w = 1300, h = 900, s = 1, now = 0, money = 5000 }
		input.injuries = { speed = 1, state = { at = 0, parts = { head = { share = 0.5 } } } }
		local function price(): boolean
			for _, e in HealthSheet.build(input) do
				if e.action and e.action.name == "treat" then
					return true
				end
			end
			return false
		end
		assert(price())
		input.money = 0
		assert(not price(), "nothing to pay it with")
	end,
	["what heals is listed beside your body, to use or to drag from"] = function()
		local Body = harness.shared("Health/Body")
		local HealthSheet = harness.shared("Menu/HealthSheet")
		local me = scene()
		local worn = new("surgery_kit")
		assert(Inventory.put(me, worn, { holder = me.uid, slot = "special1" }) == nil)
		for _, id in { "tourniquet", "bandage", "bandage" } do
			assert(Inventory.add(me, new(id)) == nil)
		end
		local body = Body.new()
		body.parts.leftLeg.heavy = true
		local function show(lobby: boolean, others: any): (any, { [string]: boolean })
			local layout = Layout.solve({
				width = 1920,
				height = 1080,
				health = true,
				lobby = lobby,
				person = me,
				others = others,
				scroll = {},
			})
			local column = layout.columns.worn
			local sheets = InventorySheet.build(layout, {
				width = 1920,
				height = 1080,
				money = if lobby then 5 else nil,
				meters = { { name = "Health", value = "1", share = 1, colour = { 1, 1, 1 } } },
				health = {
					w = column.w,
					h = column.h,
					s = 1,
					now = 0,
					body = if lobby then nil else body,
				},
				scroll = {},
			})
			local can = {}
			for _, e in sheets.columns.other do
				if e.action then
					can[`{e.action.name} {e.action.arg}`] = true
				end
			end
			return layout, can
		end
		local layout, can = show(false, {})
		assert(#layout.remedies == 3 and #layout.tiles == 3, "bandages are one line")
		for _, tile in layout.tiles do
			assert(tile.root == me.uid and Layout.tileAt(layout, middle(tile)) == tile)
			-- Only what closes the wound can be used now.
			assert(can[`useItem {tile.item.uid}`] == (tile.item.id == "tourniquet" or nil), tile.item.id)
		end
		local stash = new("@stash")
		local kit = new("medkit_field")
		assert(Inventory.add(stash, kit) == nil)
		layout, can = show(true, { stash })
		assert(#layout.remedies == 4 and can[`passItem {kit.uid}`] and can[`passItem {worn.uid}`])
		assert(HealthSheet.treats(kit) == "300 health, bleeding")
		local Body = harness.shared("Health/Body")
		local hurt = Body.new()
		assert(HealthSheet.goes(hurt, kit) == nil and HealthSheet.goes(nil, kit) == nil)
		hurt.parts.leftLeg.light = true
		assert(HealthSheet.goes(hurt, kit) == "Left leg")
	end,
	["a click on the map says where on it, and what was drawn stays on the paper"] = function()
		local Charts = harness.shared("Map/Charts")
		local MapSheet = harness.shared("Menu/MapSheet")
		local chart = Charts.get("station_street")
		local input: any =
			{ x = 30, y = 60, w = 1200, h = 600, s = 2 / 3, chart = chart, ways = {}, quests = {} }
		local plain = #MapSheet.build(input)
		input.pencil = "meet"
		local edge = chart.to
		input.drawn = {
			{
				who = 1,
				marks = { { x = 20, z = 30, kind = "loot" }, { x = edge.x, z = edge.z, kind = "danger" } },
			},
			{ who = 2, name = "Mika", marks = { { x = 60, z = 30, kind = "meet" } } },
		}
		local sheet = MapSheet.build(input)
		assert(#sheet > plain and #MapSheet.build(input) == #sheet, "it stays on the printed paper")
		local words: { [string]: any } = {}
		local paper: any = nil
		for _, e in sheet do
			if e.text and e.flat then
				words[e.text] = e
			end
			paper = if e.action and e.action.name == "draw" then e else paper
		end
		assert(words.Loot and words["Meet here (Mika)"] and words.Danger)
		assert(words.Danger.x + words.Danger.w <= paper.x + paper.w, "over the edge")
		-- There and back again.
		local cross = words.Loot
		local x, _, reach = MapSheet.place(cross.x - 14, cross.y + cross.h / 2)
		assert(math.abs(x - 20) < reach)
		local left, top = MapSheet.place(paper.x, paper.y)
		assert(math.abs(left - chart.from.x) < 1 and math.abs(top - chart.from.z) < 1)
		assert(MapSheet.place(paper.x - 5, paper.y) == nil)
	end,
	["the map drawn by hand can be looked at closer, and a click still means the same place"] = function()
		local Charts = harness.shared("Map/Charts")
		local DrawnMap = harness.shared("Menu/DrawnMap")
		local MapSheet = harness.shared("Menu/MapSheet")
		local chart = Charts.get("station_street")
		local map = chart.drawing
		assert(
			harness.shared("Items").get(map.item)
				and map.from.x <= chart.ways[1].x
				and map.to.x >= chart.ways[4].x
		)
		local input: any = {
			x = 30,
			y = 60,
			w = 1800,
			h = 900,
			s = 1,
			chart = chart,
			ways = { { name = "Bus Stop", x = 357, z = 14, open = false, note = "Closed today" } },
			quests = {},
			pencil = "loot",
			drawn = { { who = 1, marks = { { x = 20, z = 30, kind = "loot" } } } },
			view = DrawnMap.whole(map),
		}
		local room = MapSheet.room(input)
		local function random(from: number, to: number): number
			return from + math.random() * (to - from)
		end
		for _ = 1, 300 do
			local x = room.x + math.random() * room.w
			local y = room.y + math.random() * room.h
			local before = MapSheet.build(input) and { MapSheet.place(x, y) }
			if math.random() < 0.5 then
				input.view = DrawnMap.closer(map, input.view, room, random(0.6, 1.7), x, y)
			else
				input.view = DrawnMap.moved(map, input.view, room, random(-400, 400), 90)
			end
			local sheet = MapSheet.build(input)
			assert(input.view.zoom >= 1 and input.view.zoom <= DrawnMap.NEAREST and before)
			local area = 0
			for _, e in sheet do
				if e.picture then
					local piece = e.piece
					area += e.w * e.h
					assert(e.x >= room.x and e.y >= room.y and e.x + e.w <= room.x + room.w + 1)
					assert(piece.x >= -0.01 and piece.y >= -0.01, "off the picture")
					assert(piece.x + piece.w <= 1.01 and piece.y + piece.h <= 1.01, "off the picture")
				elseif e.action and e.action.name == "draw" then
					assert(math.abs(area - e.w * e.h) < 4000, `a hole in the paper: {area} of {e.w * e.h}`)
				end
			end
		end
		-- What is under the mouse stays there.
		input.view = DrawnMap.whole(map)
		MapSheet.build(input)
		local x0, z0 = MapSheet.place(room.x + room.w / 2, room.y + room.h / 2)
		input.view = DrawnMap.closer(map, input.view, room, 2, room.x + room.w / 2, room.y + room.h / 2)
		MapSheet.build(input)
		local x1, z1 = MapSheet.place(room.x + room.w / 2, room.y + room.h / 2)
		assert(math.abs(x0 - x1) < 2 and math.abs(z0 - z1) < 2, `{x0} {z0}, then {x1} {z1}`)
		input.view = nil
		MapSheet.build(input)
		assert(MapSheet.place(5, 5) == nil, "the printed one again")
	end,
	["the map shows ways out and quests on its paper, not where you are"] = harness.story(function()
		local Charts = harness.shared("Map/Charts")
		local MapSheet = harness.shared("Menu/MapSheet")
		local chart = Charts.get("station_street")
		for _, house in chart.houses do
			local a = house.at
			assert(a[1] < a[3] and a[2] < a[4], "a house is inside out")
			assert(a[1] >= chart.from.x and a[3] <= chart.to.x, "a house is off the paper")
			assert(a[2] >= chart.from.z and a[4] <= chart.to.z, "a house is off the paper")
		end
		local input: any = {
			x = 30,
			y = 60,
			w = 1200,
			h = 600,
			s = 2 / 3,
			chart = chart,
			ways = {
				{ name = "Bus Stop", x = 104, z = 30, open = true, note = "Open" },
				{ name = "Cut Fence", x = -78, z = -93, open = true, note = "Open" },
				{ name = "Army Train", x = -24, z = -80, open = true, note = "" },
			},
			quests = {
				{ text = "Leave it here", count = "0/1", x = 20, z = -20 },
				{ text = "And this too", count = "0/1", x = 20, z = -20 },
				{ text = "Kill 10 miners", count = "4/10" },
			},
		}
		local marks: { any } = {}
		local sheet = MapSheet.build(input)
		local first, second
		for _, e in sheet do
			first = if e.text == "Cut Fence" and e.fill then e else first
			second = if e.text == "Army Train" and e.fill then e else second
		end
		assert(second.y >= first.y + first.h or second.x >= first.x + first.w, "one name over the other")
		assert(#sheet < 600, `{#sheet} pieces are too many for one page`)
		-- Seen again it is the same paper, with nothing of the last time on it.
		assert(#MapSheet.build(input) == #sheet)
		for _, e in sheet do
			assert(e.x >= 29 and e.y >= 59 and e.x + e.w <= 1236 and e.y + e.h <= 670, e.text or "a line")
			if (e.text == "1" or e.text == "2") and e.round then
				table.insert(marks, e)
			end
		end
		-- One says what the sign means. Then each quest with a place once on the paper
		-- and once in the notes, never on top of each other.
		assert(#marks == 5 and math.abs(marks[2].x - marks[3].x) >= marks[2].w)
		assert(Charts.get(nil) == nil and Charts.get("nowhere") == nil)
	end),
	["a drop says in advance what the server will say"] = function()
		local me, crate, roots = scene()
		local layout = solve(me, { crate })
		local rifle = me.parts.primary
		local function drag(from: any, item: any, x: number, y: number, count: number?): any
			return Moves.drop(
				roots,
				from.uid,
				item,
				Layout.tileAt(layout, x, y),
				Layout.dropAt(layout, item, false, x, y),
				count
			)
		end
		local mag, ammo = crate.grids[1][1].item, crate.grids[1][2].item
		local mine = me.grids[1][1].item
		-- Rounds onto a magazine: load, also from another place.
		local ask = drag(crate, ammo, middle(tileOf(layout, mag)))
		assert(ask.name == "load" and ask.args[4] == 25 and ask.problem == nil)
		-- The same rounds onto a stack: merge.
		ask = drag(crate, ammo, middle(tileOf(layout, mine)))
		assert(ask.name == "merge" and ask.problem == nil)
		assert(Inventory.merge(crate, ask.args[2], me, ask.args[4], ask.args[5]) == nil)
		-- A magazine onto a gun that has one: they change places.
		ask = drag(crate, mag, middle(tileOf(layout, rifle)))
		assert(ask.name == "swap" and ask.args[5] == "magazine" and ask.problem == nil)
		assert(ask.onto.uid == rifle.parts.magazine.uid)
		rifle.parts.magazine = nil
		ask = drag(crate, mag, middle(tileOf(layout, rifle)))
		assert(ask.problem == nil and Inventory.move(crate, mag.uid, me, ask.args[4], nil, uid) == nil)
		-- A rifle where a helmet goes.
		for _, zone in layout.zones do
			if zone.slot == "helmet" then
				assert(drag(me, rifle, middle(zone)).problem == "slot")
			end
		end
		assert(drag(me, rifle, 2, 2) == nil, "nowhere")
	end,
	["looking at a move never moves anything"] = function()
		local me, crate, roots = scene()
		local rifle = me.parts.primary
		local layout = solve(me, { crate })
		for x = 0, 1900, 60 do
			for y = 0, 1070, 60 do
				Moves.drop(
					roots,
					me.uid,
					rifle,
					Layout.tileAt(layout, x, y),
					Layout.dropAt(layout, rifle, false, x, y),
					nil
				)
			end
		end
		assert(me.parts.primary == rifle and #crate.grids[1] == 2)
	end,
	["the right-click menu offers what makes sense"] = function()
		local me, crate, roots = scene()
		local function labels(root: any, item: any): string
			local list = {}
			for _, choice in Moves.choices(roots, me.uid, root.uid, item) do
				table.insert(list, choice.label)
			end
			return table.concat(list, ", ")
		end
		assert(labels(me, me.parts.primary) == "Inspect, Take magazine out, Look for more, Drop")
		assert(
			labels(crate, crate.grids[1][1].item)
				== "Take, Inspect, Put in your gun, Load 5.56 FMJ (30), Look for more",
			labels(crate, crate.grids[1][1].item)
		)
		assert(
			labels(me, me.grids[1][1].item) == "Inspect, Split, Look for more, Drop",
			labels(me, me.grids[1][1].item)
		)
	end,
	["medicine and food can be used, but only your own"] = function()
		local me, crate, roots = scene()
		local bandage = new("bandage")
		Inventory.add(me, bandage)
		local names = {}
		for _, choice in Moves.choices(roots, me.uid, me.uid, bandage) do
			names[choice.ask.name] = true
		end
		assert(names.use and names.inspect)
		assert(Moves.choices(roots, me.uid, crate.uid, bandage)[1].ask.name == "pick")
	end,
	["a closer look says what an item does and stays on the screen"] = function()
		local Inspect = harness.shared("Menu/InspectLayout")
		local seen = {}
		for _, fact in Inspect.facts(new("ammo_556_fmj", 30)) do
			seen[fact.name] = fact.value
		end
		assert(seen.Damage and seen["Worth about"])
		local me = scene()
		for _, def in harness.shared("Items").list do
			local item = new(def.id)
			for _, fact in Inspect.facts(item) do
				local line = `{def.id}: {fact.name} {fact.value}`
				assert(not string.find(line, "nil") and not string.find(line, "table"), line)
			end
			for _, other in { false, true } do
				local out = Inspect.solve({
					width = 1280,
					height = 720,
					scale = 0.67,
					item = item,
					other = if other then { item = me.parts.primary, words = "The one you carry" } else nil,
					needs = {
						"For the quest Cold Hands: 3 more",
						"For your hideout: 1 more",
						"On your wanted list",
					},
					uses = harness.shared("Items/Uses").lines(def.id),
					x = 4000,
				})
				assert(out.window.x + out.window.w <= 1280 and out.stage.h > 60, def.id)
				for _, element in out.sheet do
					if element.text then
						local low = element.y + element.h
						assert(element.y >= 0 and low <= 721, `{def.id}: {element.text} {low}`)
					end
				end
			end
		end
	end,
	["things go on with one click, or it says what is in the way"] = function()
		local Reasons = harness.shared("Menu/Reasons")
		local me, crate, roots = scene()
		local helmet, cap = new("helmet_varrow_hc"), new("helmet_clearholt_warden")
		Inventory.add(crate, helmet)
		local ask = Moves.equip(roots, me.uid, crate.uid, helmet)
		assert(ask.problem == nil and Inventory.move(crate, helmet.uid, me, ask.args[4], nil, uid) == nil)
		assert(Moves.equip(roots, me.uid, me.uid, helmet) == nil, "it's on already")
		Inventory.add(crate, cap)
		ask = Moves.equip(roots, me.uid, crate.uid, cap)
		local short = harness.shared("Items").get("helmet_varrow_hc").short
		assert(ask.name == "swap" and ask.problem == nil and ask.onto == helmet)
		assert(Inventory.swap(crate, cap.uid, me, me.uid, "helmet") == nil and me.parts.helmet == cap)
		assert(Inventory.swap(crate, helmet.uid, me, me.uid, "helmet") == nil and me.parts.helmet == helmet)
		-- No room for the old one where the new one was.
		assert(Reasons("back", cap, helmet, me) == `No room for your {short}`)
		assert(Moves.equip(roots, me.uid, crate.uid, crate.grids[1][2].item) == nil, "rounds aren't worn")
		-- A magazine for a gun that has one, and once it hasn't.
		local mag = crate.grids[1][1].item
		ask = Moves.equip(roots, me.uid, crate.uid, mag)
		assert(ask.name == "swap" and ask.problem == nil)
		me.parts.primary.parts.magazine = nil
		assert(Moves.equip(roots, me.uid, crate.uid, mag).problem == nil)
		-- Rounds that don't fit.
		assert(
			Reasons("caliber", new("ammo_9mm_fmj"), mag, me)
				== `{harness.shared("Items").get(mag.id).short} takes 5.56, this is 9x19`,
			Reasons("caliber", new("ammo_9mm_fmj"), mag, me)
		)
		for _, def in harness.shared("Items").list do
			for _, problem in { "slot", "space", "caliber", "worn", "armor", "clash", "nothing" } do
				local words = Reasons(problem, new(def.id), me.parts.primary, me)
				assert(#words > 5 and #words < 80 and not string.find(words, "nil"), `{def.id}: {words}`)
			end
		end
	end,
	["a stack is split into any two parts"] = function()
		local Split = harness.shared("Menu/SplitLayout")
		local me, crate, roots = scene()
		local ammo = me.grids[1][1].item
		local ask = Moves.split(roots, me.uid, ammo, 13)
		assert(ask.problem == nil)
		assert(Inventory.move(me, ammo.uid, me, ask.args[4], ask.args[5], uid) == nil)
		assert(ammo.count == 27 and #me.grids[1] + #me.grids[2] >= 2)
		local layout = solve(me, { crate })
		local mag, more = crate.grids[1][1].item, crate.grids[1][2].item
		assert(Moves.most(ammo, tileOf(layout, mag)) == 27)
		assert(Moves.most(ammo, tileOf(layout, more)) == 27 and Moves.most(ammo, nil) == 27)
		local _, track = Split.solve({
			width = 1280,
			height = 720,
			scale = 0.67,
			id = ammo.id,
			title = "Split",
			count = 5,
			most = 26,
			all = 27,
		})
		assert(Split.at(track, 0, 26) == 1 and Split.at(track, 1280, 26) == 26)
		for x = track.x, track.x + track.w do
			local count = Split.at(track, x, 26)
			assert(count >= 1 and count <= 26 and count % 1 == 0)
		end
	end,
	["the menu of an item stays on the screen, and its lines can be hit"] = function()
		local Choice = harness.shared("Menu/ChoiceLayout")
		local me, crate, roots = scene()
		local mag = crate.grids[1][1].item
		local list = Moves.choices(roots, me.uid, crate.uid, mag)
		for _, at in { { 5, 5 }, { 1275, 715 } } do
			local sheet, box = Choice.solve({
				width = 1280,
				height = 720,
				scale = 0.67,
				x = at[1],
				y = at[2],
				name = "30rd magazine",
				choices = list,
				why = { [3] = "Take the magazine out first" },
				keys = true,
			})
			assert(box.x >= 0 and box.y >= 0 and box.x + box.w <= 1280 and box.y + box.h <= 720)
			local hit = {}
			for y = box.y, box.y + box.h - 1 do
				local action = Sheet.at(sheet, box.x + 20, y)
				if action then
					hit[action.arg] = true
				end
			end
			for i in list do
				assert(hit[i], i)
			end
		end
	end,
	["a closer look holds it next to what you have"] = function()
		local Compare = harness.shared("Menu/Compare")
		local Inspect = harness.shared("Menu/InspectLayout")
		local me, crate = scene()
		assert(Compare(me, me.parts.primary) == nil)
		assert(Compare(me, crate.grids[1][1].item).item == me.parts.primary.parts.magazine)
		me.parts.primary.parts.magazine.rounds = { "ammo_556_fmj" }
		local other = Compare(me, new("ammo_556_ap"))
		assert(other.item.id == "ammo_556_fmj")
		local function colours(item: any, beside: any): (number, number)
			local out = Inspect.solve({
				width = 1920,
				height = 1080,
				scale = 1,
				item = item,
				other = { item = beside, words = "" },
				needs = {},
			})
			local better, worse = 0, 0
			for _, element in out.sheet do
				better += if element.text and element.colour == Look.good then 1 else 0
				worse += if element.text and element.colour == Look.bad then 1 else 0
			end
			return better, worse
		end
		local better, worse = colours(new("ammo_556_ap"), other.item)
		assert(better > 0 and worse == 0, `{better} {worse}`)
		better, worse = colours(other.item, new("ammo_556_ap"))
		assert(better == 0 and worse > 0, `{better} {worse}`)
		-- A hair more or less stays white.
		local worn, full = new("carrier_strake_op6"), new("carrier_strake_op6")
		full.durability = (full.durability or 45) * 0.97
		better, worse = colours(worn, full)
		assert(better == 0 and worse == 0, `{better} {worse}`)
	end,
	["a fallen soldier's tag shows on the body and can only be taken"] = function()
		local body, me = new("@person"), new("@person")
		local tag = new("soldier_tag")
		tag.tag = { name = "Somebody", level = 12 }
		body.parts = { tag = tag }
		assert(#Inventory.repair(body) == 0)
		local layout =
			Layout.solve({ width = 1920, height = 1080, person = me, others = { body }, scroll = {} })
		local seen = false
		for _, tile in layout.tiles do
			seen = seen or (tile.item == tag and tile.note == "Lv 12")
		end
		assert(seen)
		local spot = Inventory.quickSpot(me, tag)
		assert(spot and spot.slot == nil, "not worn")
		assert(Inventory.move(body, tag.uid, me, { holder = me.uid, slot = "tag" }, nil, uid) == "slot")
		assert(Inventory.move(body, tag.uid, me, spot, nil, uid) == nil)
		assert(harness.shared("Menu/InspectLayout").facts(tag)[1].value == "Somebody, level 12")
	end,
	["a shut box of rounds says how many are in it"] = function()
		assert(Layout.note(new("ammobox_545")) == "30" and Layout.note(new("ammo_545_fmj", 7)) == "7")
	end,
	["pockets and bags that weren't gone through say so, and a click there picks one"] = function()
		local Search = harness.shared("Inventory/Search")
		local body, me = new("@person"), new("@person")
		local rig, bag = new("rig_grimwald_t56"), new("daypack")
		body.parts = { rig = rig, backpack = bag }
		local pills, tin = new("painkillers"), new("ration_can")
		assert(Inventory.add(rig, pills) == nil and Inventory.add(bag, tin) == nil)
		local seen = { [rig.uid] = true, [bag.uid] = true }
		local function look(first: string?): (any, any, any)
			local item = Search.next(body, seen, first)
			local view = Search.view(body, seen, if item then Search.finding(body, item, 1, 0) else nil)
			local layout =
				Layout.solve({ width = 1920, height = 1080, person = me, others = { view }, scroll = {} })
			local notes = {}
			for _, heading in layout.headings do
				if heading.column == "other" then
					notes[heading.text] = heading.note or ""
				end
			end
			return layout, notes, view
		end
		local layout, notes, view = look()
		assert(notes.Rig == "Searching" and notes.Backpack == "Search" and notes.Pockets == "")
		assert(notes.Body == "" and #layout.seekers == 3 and layout.finding.column == "other")
		local seeker = layout.seekers[2]
		local hit = Layout.seekerAt(layout, seeker.x + 5, seeker.y + 5)
		assert(hit and hit.uid == bag.uid and hit.root == body.uid)
		assert(Layout.seekerAt(layout, seeker.x + 5, seeker.y - 5) == nil)
		-- The cells of what waits do the same, and those being searched are covered.
		local cells = layout.seekers[3]
		hit = Layout.seekerAt(layout, cells.x + cells.w / 2, cells.y + cells.h / 2)
		assert(cells.h > seeker.h * 2 and hit and hit.uid == bag.uid)
		for _, zone in layout.zones do
			local how = if zone.holder == rig.uid
				then "now"
				elseif zone.holder == bag.uid then "later"
				else nil
			assert(zone.unseen == how, zone.holder)
		end
		local names = {}
		for _, choice in
			Moves.choices({ [me.uid] = me, [body.uid] = view }, me.uid, body.uid, view.parts.backpack)
		do
			names[choice.label] = choice.ask
		end
		assert(names.Search.name == "search" and names.Search.args[2] == bag.uid and names.Take)
		_, notes = look(bag.uid)
		assert(notes.Rig == "Search" and notes.Backpack == "Searching")
		seen[pills.uid], seen[tin.uid] = true, true
		layout, notes = look()
		assert(notes.Rig == "" and notes.Backpack == "" and #layout.seekers == 0 and layout.finding == nil)
		-- The same for a bag on one's own back.
		seen[tin.uid] = nil
		me.parts = { backpack = bag }
		local mine = Search.view(me, seen, Search.finding(me, tin, 1, 0))
		layout = Layout.solve({ width = 1920, height = 1080, person = mine, others = {}, scroll = {} })
		assert(layout.finding.column == "carried" and layout.seekers[1].uid == bag.uid)
	end,
	["a quick move goes to the other side"] = function()
		local me, crate, roots = scene()
		local ammo = me.grids[1][1].item
		local ask = Moves.quick(roots, me.uid, me.uid, ammo, crate.uid)
		assert(ask.name == "send" and ask.problem == nil and Inventory.send(me, ammo.uid, crate) == nil)
		assert(Inventory.count(crate.grids[1][2].item) == 60, "onto the rounds that lie there")
		ammo = crate.grids[1][2].item
		assert(Moves.quick(roots, me.uid, crate.uid, ammo, crate.uid).name == "pick")
		assert(Moves.quick(roots, me.uid, me.uid, me.parts.primary, nil) == nil)
	end,
	["a case in the stash opens above it, and its name closes it"] = function()
		local me, stash = new("@person"), new("@stash")
		local case, rounds = new("case_ammo"), new("ammo_556_fmj", 40)
		Inventory.add(stash, case)
		Inventory.add(case, rounds)
		local roots = { [me.uid] = me, [stash.uid] = stash }
		local names = {}
		for _, choice in Moves.choices(roots, me.uid, stash.uid, case) do
			names[choice.label] = choice.ask
		end
		assert(names.Open and names.Open.name == "open" and names.Open.args[2] == case.uid)
		local layout = Layout.solve({
			width = 1920,
			height = 1080,
			person = me,
			others = { stash },
			opened = { { root = stash, bag = case } },
			scroll = {},
		})
		local tile = tileOf(layout, rounds)
		assert(tile.root == stash.uid and tile.y < tileOf(layout, case).y)
		local closer = layout.closers[1]
		assert(Layout.closerAt(layout, middle(closer)) == case.uid)
		assert(Layout.closerAt(layout, middle(tile)) == nil)
		-- From there to the rest of the stash and to yourself.
		local quick = Moves.quick(roots, me.uid, stash.uid, rounds, stash.uid)
		assert(quick.name == "pick" and quick.problem == nil)
		local wrong = new("painkillers")
		Inventory.add(stash, wrong)
		local x, y = middle(tileOf(layout, case))
		local ask = Moves.drop(roots, stash.uid, wrong, Layout.tileAt(layout, x, y), nil)
		assert(ask.problem == "kind", ask.problem)
	end,
	["your soldier stands where the screen has room, whole"] = function()
		local Set, Stand = harness.shared("Menu/Set"), harness.shared("Menu/Stand")
		local Vector3 = harness.Vector3
		local head = Stand.pose(nil, 0).parts.Head.Position
		assert(head.Y > 4 and head.Y < 5.2, "on their feet")
		local gear = { x = 0.17, top = 0.09, bottom = 0.52, field = 32, turn = -8, tip = -11 }
		for _, shot in { Set.MENU, gear } do
			for _, aspect in { 16 / 9, 2.04, 4 / 3 } do
				local camera = Set.camera(shot, aspect)
				local half = math.tan(math.rad(shot.field / 2))
				local function seen(at: any): (number, number)
					local to = camera:PointToObjectSpace(at)
					return 0.5 + to.X / -to.Z / half / aspect / 2, 0.5 - to.Y / -to.Z / half / 2
				end
				local x, top = seen(Vector3.new(0, 5.5, 0))
				local _, bottom = seen(Vector3.new(0, 0, 0))
				assert(math.abs(x - shot.x) < 0.02, `sideways {x}`)
				assert(
					math.abs(top - shot.top) < 0.04 and math.abs(bottom - shot.bottom) < 0.04,
					`{top} {bottom}`
				)
				-- Inside the tunnel, or there would be a wall in between.
				local at = camera.Position
				assert(at.X > -11 and at.X < 8.8 and at.Y > 1 and at.Y < 10 and at.Z < 26, tostring(at))
			end
		end
	end,
	["every long gun is whole on the main menu, in both hands"] = function()
		local Set, Stand = harness.shared("Menu/Set"), harness.shared("Menu/Stand")
		local Guns, Grip, Vector3 = harness.shared("Guns"), harness.shared("View/Grip"), harness.Vector3
		local shot, aspect = Set.MENU, 16 / 9
		local camera, half = Set.camera(shot, aspect), math.tan(math.rad(shot.field / 2))
		for _, gun in Guns.list do
			if gun.hold == "pistol" then
				continue
			end
			local pose, rig = Stand.pose(gun, 0), gun.rig
			for _, z in { rig.min.Z, rig.max.Z } do
				local at = pose.gun * (Vector3.new(0, 0, z) * Size.SCALE)
				local to = camera:PointToObjectSpace(at)
				local x, y = 0.5 + to.X / -to.Z / half / aspect / 2, 0.5 - to.Y / -to.Z / half / 2
				assert(x > 0.35 and x < 1 and y > 0 and y < 1 and at.Y > 0.3, `{gun.id} {x} {y} {at.Y}`)
			end
			local grip = pose.gun * (rig.points.PistolGrip * Size.SCALE)
			local right = (pose.parts.RightHand.Position - grip).Magnitude
			assert(right < 0.5, `{gun.id} {right}`)
			local left = pose.gun:PointToObjectSpace(pose.parts.LeftHand.Position)
			local under = rig.grips.under
			local z = math.clamp(left.Z / Size.SCALE, under[1].Z, under[#under].Z)
			local off = (left - Grip.under(rig, z) * Size.SCALE).Magnitude
			assert(off < 0.75, `{gun.id} {off}`)
		end
	end,

	["every item's name can be read in full in one cell"] = function()
		local Items = harness.shared("Items")
		local Letters = harness.shared("Menu/Letters")
		local short = {}
		for _, s in { 1, 0.75, 0.57 } do
			-- Small letters may use a bit of the margin on the right.
			local room = 52 * s - 1 - 6 * s
			for _, def in Items.list do
				local lines, size = Look.name(def.short, room, 17 * s)
				for _, line in lines do
					if #lines > 2 or Letters.width(line, math.floor(size + 0.5)) > room + 1.6 then
						short[def.id] = `{def.short} {size}`
					end
				end
			end
		end
		local list = {}
		for _, name in short do
			table.insert(list, name)
		end
		table.sort(list)
		assert(#list == 0, `too long for a cell: {table.concat(list, ", ")}`)
	end,
	["long words of a quest go on a second line and end in dots"] = function()
		local text = "Medrow field trauma kit: leave it behind the gas station counter"
		local lines = Look.wrap(text, 400, 22, 2)
		assert(#lines == 2 and table.concat(lines, " ") == text)
		lines = Look.wrap(text, 200, 22, 2)
		assert(#lines == 2 and string.sub(lines[2], -3) == "...")
		assert(#Look.wrap("Kill 5", 400, 22, 2) == 1)
	end,
	["the tick of something found never lies on its number"] = function()
		local Look = harness.shared("Menu/Look")
		for _, s in { 1, 768 / 1080, 2 } do
			for _, note in { "", "60", "30/30", "4,640", "500000" } do
				local cell, sheet = math.floor(60 * s), {}
				Look.tile(
					sheet,
					0,
					0,
					cell,
					cell,
					s,
					{ sort = "goods", name = "Wire", note = note, found = true }
				)
				local strip, tick = nil, nil
				for _, e in sheet do
					if e.fill == Look.back then
						strip, tick = if tick and note ~= "" then tick else nil, e
					end
				end
				assert(tick and tick.y >= 0, "no tick")
				assert(
					strip == nil or tick.x + tick.w <= strip.x or tick.y + tick.h <= strip.y,
					`{note} is half behind the tick at {s}`
				)
			end
		end
	end,
}
