--!strict
-- The whole client on a pretend computer (tests/machine): the lobby's pages
-- clicked through at random, and what keys and fingers do at the wrong moment.
local clicker = require("./clicker")
local roblox = require("@lune/roblox")
local harness = require("./harness")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")

local function lobby(width: number, height: number): any
	local c = clicker.new(5, width, height, "some")
	assert(c:where() == "intro")
	return c
end

local function button(c: any, name: string, arg: any): any
	for _, each in c:buttons() do
		if each.action.name == name and (arg == nil or each.action.arg == arg) then
			return each
		end
	end
	return nil
end

local function press(c: any, name: string, arg: any)
	c:click(assert(button(c, name, arg), `no {name} {arg}`))
end

local function wait(m: any, seconds: number)
	for _ = 1, seconds * 30 do
		m.step(1 / 30)
	end
end

local function seen(c: any, each: any): boolean
	return each ~= nil and each.x > 0 and each.x < c.m.width and each.y > 0 and each.y < c.m.height
end

return {
	["somebody clicks through the lobby at random"] = function()
		for seed, screen in { { 1920, 1080, "full" }, { 1024, 768, "new" }, { 844, 390, "poor" } } do
			local c = clicker.new(seed, screen[1] :: number, screen[2] :: number, screen[3] :: any)
			c.resize = seed == 1
			for _ = 1, 100 do
				c:act()
			end
			for what, about in c.found do
				error(`seed {seed}: {what} after {about.first}`)
			end
		end
	end,

	["going round all pages leaves nothing behind"] = harness.story(function()
		local c = lobby(1366, 768)
		press(c, "back")
		local function round()
			for _, page in
				{
					"traders",
					"hideout",
					"guns",
					"quests",
					"market",
					"insurance",
					"handbook",
					"messages",
					"stash",
				}
			do
				press(c, "go", page)
			end
			press(c, "go", "raid")
			c:wait(1)
		end
		for _ = 1, 3 do -- pictures of guns are made one after another, and stay
			round()
		end
		local alive, connections = c.m.alive, c.m.connections
		for _ = 1, 6 do
			round()
		end
		-- A box that is drawn round for the first time keeps its corner. What a page
		-- leaves behind would be there six times.
		assert(c.m.alive < alive + 6 * 3, `{alive} are {c.m.alive} now`)
		assert(c.m.connections == connections, "something still listens")
	end),

	["Backspace goes back one step and Enter presses the light button"] = harness.story(function()
		local c = lobby(1920, 1080)
		local function push(name: string, where: string)
			c.m.push(name)
			c:wait(0.5)
			assert(c:where() == where, `{name}: {c:where()}, not {where}`)
		end
		push("Return", "menu")
		press(c, "go", "traders")
		press(c, "trader")
		push("Backspace", "traders") -- all of them again
		push("Backspace", "menu")
		press(c, "go", "stash")
		push("Backspace", "menu")
		press(c, "go", "hideout")
		push("Backspace", "menu")
		-- Once there is nothing left to go back from, it stays.
		push("Backspace", "menu")
		local before = button(c, "start") or button(c, "step")
		assert(before, "no way to a raid")
		c.m.push("Return")
		c:wait(0.5)
		assert(button(c, "place") or button(c, "way"), "the steps before a raid")
	end),
	["what is kept ready for the lobby rests during a raid"] = function()
		local c = lobby(1366, 768)
		c:wait(1)
		local gui = c.m.player.PlayerGui:FindFirstChild("Warm")
		assert(gui and gui.Enabled and #gui:GetChildren() > 50)
		c.m.player:SetAttribute("InRaid", true)
		c:wait(0.1)
		assert(not gui.Enabled, "the pictures of the menu stay loaded out there")
		c.m.player:SetAttribute("InRaid", false)
		c:wait(0.1)
		assert(gui.Enabled)
	end,

	["the room behind a page is never put away and back in one frame"] = harness.story(function()
		for _, save in { "new", "some" } do
			local c = clicker.new(3, 1920, 1080, save :: any)
			local place = c.m.client("MenuPlace")
			local hide, frame = place.hide, place.frame
			local hid, drew = false, false
			place.hide = function(...)
				hid = true
				return hide(...)
			end
			local rest = place.rest
			place.rest = function(...)
				hid = true
				return rest(...)
			end
			place.frame = function(...)
				drew = true
				return frame(...)
			end
			local function look(page: string)
				c:wait(0.5)
				for _ = 1, 4 do
					hid, drew = false, false
					c:step(1 / 60)
					assert(not (hid and drew), page)
				end
			end
			look(c:where())
			if save == "new" then
				assert(c:where() == "create" and drew)
				continue
			end
			press(c, "back")
			look("menu")
			for _, page in
				{
					"traders",
					"hideout",
					"guns",
					"quests",
					"market",
					"insurance",
					"player",
					"uniform",
					"handbook",
					"messages",
					"settings",
				}
			do
				press(c, "go", page)
				look(page)
			end
		end
	end),

	["it stays dark behind a page until the lamps shine, also after the hideout"] = function()
		local c = lobby(1920, 1080)
		local place = c.m.client("MenuPlace")
		local veil, dark = place.veil, nil
		place.veil = function(...)
			dark = veil(...)
			return dark
		end
		press(c, "back")
		c:wait(4)
		assert(dark == 0)
		press(c, "go", "hideout")
		c:wait(4)
		-- Out of the world the clothes lose their pictures, so they are asked for again.
		local figure, waits = c.m.client("Figure"), false
		local frame = figure.frame
		figure.frame = function(self: any, ...)
			frame(self, ...)
			waits = waits or (self.trader == nil and self.patient)
		end
		-- From down in a room the place of the menu is far away. It comes along, and until
		-- its lamps shine it is light without them.
		local lighting = c.m.game:GetService("Lighting")
		local function light(): number
			return lighting.Ambient.R * 255
		end
		press(c, "room", "kitchen")
		c:wait(0.1)
		press(c, "go", "raid")
		c:wait(0.1)
		assert(dark == 0 and light() > 120, "somebody black stands there")
		c:wait(3)
		assert(dark == 0 and math.abs(light() - 58) < 1.5)
		press(c, "go", "hideout")
		c:wait(1)
		press(c, "room", "kitchen")
		c:wait(4)
		waits = false
		press(c, "go", "raid")
		c:step(1 / 60)
		assert(not waits, "nobody stands there, and a copy of them was drawn all the while")
		c:wait(0.8)
		assert(dark == 0, "black after the hideout")
		c:wait(3)
		assert(dark == 0)
		press(c, "go", "traders")
		c:wait(0.2)
		press(c, "trader", "quartermaster")
		c:wait(4)
		assert(dark == 0, "the trader never comes")
	end,

	["a drifter is only seen once all of them is there"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		c:wait(4)
		local seen = 0
		local figure = c.m.client("Figure")
		local frame = figure.frame
		figure.frame = function(self: any, ...)
			frame(self, ...)
			if self.trader == "drifter" then
				seen += 1
				for _, part in if self.patient and self.model then self.model:GetChildren() else {} do
					assert(not part:IsA("BasePart") or part.LocalTransparencyModifier > 0.9, "half done")
				end
			end
		end
		press(c, "step", "who")
		c:wait(12)
		assert(seen > 0, "no drifter stands there")
	end,

	["a part is bought at the gun and goes right on it"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		press(c, "go", "guns")
		c:wait(1)
		local Money = c.m.shared("Economy/Money")
		local home = c.m.client("InventoryClient").stash
		local before = Money.has(home())
		local places: { any } = {}
		for _, each in c:buttons() do
			if each.action.name == "place" then
				table.insert(places, each)
			end
		end
		for _, each in places do
			c:click(each)
			c:wait(0.2)
			local part: any = nil
			for _, one in c:buttons() do
				if one.action.name == "part" and one.action.arg.count == 0 then
					part = part or one
				end
			end
			if part == nil then
				continue
			end
			local want = part.action.arg
			c:click(part)
			c:wait(0.2)
			assert(Money.has(home()) == before, "one click is only a question")
			local again: any = nil
			for _, one in c:buttons() do
				if one.action.name == "part" and one.action.arg.part == want.part then
					again = one
				end
			end
			c:click(assert(again))
			c:wait(1)
			if Money.has(home()) < before then
				local found = false
				for _, root in c.m.client("InventoryClient").roots() do
					c.m.shared("Inventory").walk(root, function(item: any)
						for slot, part in item.parts or {} do
							found = found or slot == want.slot and part.id == want.part
						end
						return false
					end)
				end
				assert(found, `{want.part} was paid but isn't on the gun`)
				return
			end
		end
		error("nothing could be bought")
	end,

	["a gun is saved, taken apart and put together again with one click"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		press(c, "go", "guns")
		c:wait(1)
		press(c, "builds", "builds")
		c:wait(0.2)
		press(c, "save")
		c:wait(1)
		assert(button(c, "save", nil) == nil, "saved already")
		local client = c.m.client("InventoryClient")
		local function parts(): number
			local count = 0
			for _, root in client.roots() do
				c.m.shared("Inventory").walk(root, function(item: any)
					for _ in
						if item.id == "ar556_sentry" or item.parts and not item.grids
							then item.parts or {}
							else {}
					do
						count += 1
					end
					return false
				end)
			end
			return count
		end
		local before = parts()
		-- Something comes off.
		local places: { any } = {}
		for _, each in c:buttons() do
			if each.action.name == "place" then
				table.insert(places, each)
			end
		end
		for _, each in places do
			c:click(each)
			c:wait(0.2)
			if button(c, "off", nil) then
				press(c, "off")
				c:wait(1)
			end
			if parts() < before then
				break
			end
			c:click(each)
			c:wait(0.2)
		end
		assert(parts() < before, "nothing came off")
		if button(c, "build", 1) == nil then
			for _, each in c:buttons() do
				if each.action.name == "place" then
					c:click(each) -- the same place again leaves it
					c:wait(0.2)
					if button(c, "build", 1) then
						break
					end
					c:click(each)
					c:wait(0.2)
					if button(c, "build", 1) then
						break
					end
				end
			end
		end
		press(c, "build", 1)
		c:wait(1)
		assert(parts() == before, `{parts()} of {before}`)
	end,

	["the key for the gear leaves the page that is open"] = function()
		local c = lobby(1920, 1080)
		c.m.key("Tab")
		c:wait(0.2)
		assert(c:where() == "intro", "that is read first")
		press(c, "back")
		for _, page in { "market", "hideout", "settings" } do
			press(c, "go", page)
			assert(c.at == page)
			c.m.key("Tab")
			c:wait(0.2)
			assert(c:where() == "gear" and c.at == nil, `both the gear and {page}`)
			c.m.key("Tab")
			c:wait(0.2)
			assert(c:where() == "menu")
		end
	end,

	["leaving for the raid closes the gear too"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		press(c, "go", "stash")
		assert(c:where() == "gear")
		-- The real lobby's server knows nothing of this and is not to say otherwise.
		local hear = c.m.hear
		c.m.hear = function(name: string, ...)
			if name ~= "LobbyState" then
				hear(name, ...)
			end
		end
		hear("LobbyState", {
			me = 1,
			leader = 1,
			squad = { { id = 1, name = "player1", ready = true, away = false } },
			invites = {},
			others = {},
			queue = { leavesAt = c.m.now, players = 1, going = true, late = false },
		})
		c:step()
		assert(c:where() == "menu")
		-- The loading screen of the raid is up from now on, until it fails.
		local gui = c.m.player.PlayerGui
		c:wait(1)
		local way = assert(gui:FindFirstChild("Loading"), "nothing says that they are leaving")
		local function says(words: string): boolean
			for _, thing in way:GetDescendants() do
				if thing:IsA("TextLabel") and string.find(thing.Text, words, 1, true) then
					return thing.TextTransparency < 0.01
				end
			end
			return false
		end
		assert(says("LOWER TOWN") and says("Going to the raid") and not says("longer than usual"))
		c:wait(15)
		assert(says("longer than usual"))
		c.m.hear("TravelNews", { text = "Roblox didn't answer, trying again", try = 2, of = 5 })
		c:step()
		assert(says("trying again (2 of 5)") and not says("longer than usual"))
		c.m.hear("TravelNews", nil)
		hear("LobbyState", {
			me = 1,
			leader = 1,
			squad = { { id = 1, name = "player1", ready = false, away = false } },
			invites = {},
			others = {},
		})
		c:step()
		assert(gui:FindFirstChild("Loading") == nil, "it stays although they don't go")
	end,

	["the squad stands around you, dressed as they are, until they go"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		local m = c.m
		local folder = m.storage.Mannequins
		for _, id in { "2", "3" } do
			local model = folder:FindFirstChild("1"):Clone()
			model.Name = id
			model:SetAttribute("Gun", if id == "2" then "vk74_stray" else nil)
			model.Parent = folder
		end
		local world, me = c.world, c.player
		local function join(id: number): any
			local mate = world.join(id)
			c:wait(1)
			world.ask(me, "LobbyAsk", "look", id)
			local card = world.last(me, "PersonCard")[1]
			assert(card.id == id and card.raids == 0 and card.level == 1)
			world.ask(me, "LobbyAsk", "look", { id })
			world.ask(me, "LobbyAsk", "invite", id)
			world.ask(mate, "LobbyAsk", "accept", 1)
			c:wait(3)
			return mate
		end
		local function figures(): number
			local count = 0
			for _, thing in m.workspace.MenuPlace:GetChildren() do
				count += if thing.Name == "Figure" then 1 else 0
			end
			return count
		end
		local function names(): string
			local list = {}
			for _, front in c:front() do
				for _, element in front.sheet do
					if element.text and string.match(element.text, "^Player[23]$") then
						table.insert(list, element.text)
					end
				end
			end
			table.sort(list)
			return table.concat(list, " ")
		end
		c:wait(3)
		local before = figures()
		join(2)
		local third = join(3)
		assert(figures() == before + 2, `{figures()} stand there`)
		assert(names() == "Player2 Player3", names())
		press(c, "go", "stash")
		c:wait(0.3)
		assert(figures() == before, "in front of what you wear")
		m.key("Tab")
		c:wait(1)
		assert(figures() == before + 2)
		world.quit(third)
		c:wait(1)
		assert(figures() == before + 1 and names() == "Player2")
		world.ask(me, "LobbyAsk", "leave")
		c:wait(1)
		assert(figures() == before and names() == "")
	end,

	["a friend asks on another page, and from there on one always sees what the squad does"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		local world = c.world
		local mate = world.join(2)
		c:wait(1)
		local function reads(what: string): boolean
			for _, front in c:front() do
				for _, element in front.sheet do
					if element.text and string.find(element.text, what, 1, true) then
						return true
					end
				end
			end
			return false
		end
		press(c, "go", "traders")
		c:wait(0.5)
		world.ask(mate, "LobbyAsk", "invite", 1)
		c:wait(0.5)
		assert(reads("Player2") and reads("invites you"))
		press(c, "accept", 2)
		c:wait(0.5)
		assert(not reads("Quartermaster") and reads("Your squad waits for you"), "not led to the squad")
		press(c, "ready", true)
		c:wait(0.3)
		assert(reads("Your leader can start"))
		press(c, "go", "stash")
		c:wait(0.3)
		-- Whatever one looks at, news of the squad is there.
		world.ask(mate, "LobbyAsk", "late", true)
		c:wait(0.3)
		assert(reads("Your leader picked another time"), "no news over the gear")
		world.quit(mate)
		c:wait(0.3)
		assert(reads("Player2 left the game"))
		c:wait(5)
		assert(not reads("Player2 left the game"))
	end,

	["a friend in another lobby is named in the main menu, and one click asks to go there"] = function()
		local c = clicker.new(5, 1920, 1080, "some")
		local asked = 0
		local function online(): any
			asked += 1
			local place = 11
			return { { VisitorId = 7, UserName = "zoe_7", DisplayName = "Zoe", PlaceId = place } }
		end
		c.m.methods(c.m.player, {
			GetFriendsOnlineAsync = online,
			IsFriendsWithAsync = function()
				return false
			end,
		})
		c.m.methods(c.m.game, { PlaceId = 11 })
		press(c, "back")
		c:wait(1)
		local function reads(what: string): boolean
			for _, front in c:front() do
				for _, element in front.sheet do
					if element.text and string.find(element.text, what, 1, true) then
						return true
					end
				end
			end
			return false
		end
		assert(reads("Zoe is playing"))
		for _, to in { "who", "where", "ready" } do
			press(c, "step", to)
		end
		c:wait(0.5)
		assert(reads("Friends playing") and asked == 1, `asked {asked} times`)
		press(c, "visit", 7)
		c:wait(0.5)
		assert(reads("Raids open when the game is published")) -- nobody travels in here
		-- Somebody new to you can be made a friend from their card, oneself can't.
		c.world.join(2)
		c:wait(1)
		press(c, "look", 2)
		c:wait(0.5)
		press(c, "befriend", 2)
		c:wait(0.5)
		assert(button(c, "befriend") == nil)
		press(c, "look", 1)
		c:wait(0.5)
		assert(button(c, "befriend") == nil)
	end,

	["on a phone the main menu opens at its buttons and can be moved"] = function()
		local c = lobby(844, 390)
		press(c, "back")
		assert(seen(c, button(c, "step", "who")) and seen(c, button(c, "go", "traders")))
		local settings = button(c, "go", "settings")
		assert(not seen(c, settings) and c:near(settings), "a finger can't get there")
		press(c, "step", "who")
		assert(c:near(button(c, "step", "where")), "a finger can't get on")
		press(c, "step", "where")
		press(c, "step", "ready")
		assert(seen(c, button(c, "start")))
	end,

	["in a small window the mouse gets to the whole page"] = function()
		local c = lobby(900, 700)
		assert(c:near(button(c, "back")))
		c:click(button(c, "back"))
		press(c, "go", "market")
		assert(not seen(c, button(c, "go", "settings")), "this window has room for it all")
		press(c, "go", "settings")
		assert(c.at == "settings")
		press(c, "go", "stash")
		press(c, "go", "raid")
		assert(c:where() == "menu")
	end,

	["in the handbook one gets from a gun to its rounds"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		press(c, "go", "handbook")
		press(c, "shelf", 1)
		press(c, "item", "vk47_bastion")
		assert(button(c, "want", "vk47_bastion"), "another one is shown")
		press(c, "item", "mag_vk47_30b")
		c:step()
		local picked = button(c, "want", "mag_vk47_30b")
		assert(picked and button(c, "group", nil), "the shelf didn't open")
		press(c, "want", "mag_vk47_30b")
		-- And from what a room needs right to its page.
		press(c, "go", "hideout")
		c:wait(1)
		press(c, "room", "workbench")
		c:wait(1)
		local need = assert(button(c, "lookup"), "nothing to look up")
		c:click(need)
		c:step()
		assert(
			c.at == "handbook" and button(c, "want", need.action.arg),
			"the handbook is open somewhere else"
		)
	end,

	["what is sold from the stash lies on the right table"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		c:wait(1)
		local mine = c.m.client("InventoryClient")
		local moves = harness.shared("Menu/InventoryMoves")
		local function lies(id: string): any
			for _, placed in mine.stash().grids[1] do
				if placed.item.id == id then
					return placed.item
				end
			end
			return nil
		end
		local item = lies("trail_camera")
		item.found = true -- as if it came from a raid
		local ways: { [string]: string } = {}
		for _, choice in moves.choices(mine.roots(), mine.person().uid, mine.stash().uid, item) do
			if string.sub(choice.label, 1, 5) == "Sell " then
				ways[choice.ask.args[1]] = choice.ask.args[2]
			end
		end
		press(c, "go", "market")
		c.m.client("MarketScreen").open(assert(ways.market, "not for the market"))
		c:wait(0.2)
		assert(button(c, "nudge"), "no price to set")
		press(c, "go", "traders")
		c.m.client("TraderScreen").open(assert(ways.traders, "nobody buys it"))
		c:wait(0.2)
		press(c, "sell")
		c:wait(1)
		assert(lies("trail_camera") == nil, "it is still here")
	end,

	["what came home in the backpack sells straight from there"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		local mine, moves = c.m.client("InventoryClient"), harness.shared("Menu/InventoryMoves")
		local data = c.world.saved.player_1
		local bag = data.person.parts.backpack
		if bag == nil then
			bag = Inventory.new("daypack", "bag")
			data.person.parts.backpack = bag
		end
		bag.grids = { {} }
		local watch = Inventory.new("old_watch", "watch")
		assert(Inventory.add(bag, watch) == nil)
		c.world.load("InventoryServer").touched(c.player)
		c:wait(0.5)
		-- The right-click menu leads there as well, but the market only takes from the stash.
		local ways: { string } = {}
		for _, choice in moves.choices(mine.roots(), mine.person().uid, mine.person().uid, watch) do
			if string.sub(choice.label, 1, 5) == "Sell " then
				table.insert(ways, choice.ask.args[1])
			end
		end
		assert(table.concat(ways, " ") == "traders", table.concat(ways, " "))
		press(c, "go", "traders")
		press(c, "trader", "broker")
		press(c, "mode", "sell")
		press(c, "carried", true)
		press(c, "give", "watch")
		press(c, "carried", false)
		press(c, "sell")
		c:wait(1)
		assert(Inventory.find(data.person, "watch") == nil, "it is still in the bag")
	end,

	["from the last page before a raid one gets to the gear and back there"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		press(c, "go", "stash")
		assert(button(c, "go", "raid").text == "Main menu")
		press(c, "go", "raid")
		press(c, "step", "who")
		press(c, "step", "where")
		press(c, "step", "ready")
		for _, page in { "stash", "sets" } do
			press(c, "go", page)
			c:wait(0.2)
			assert(button(c, "go", "raid").text == "Back to the raid", page)
			press(c, "go", "traders")
			press(c, "go", "raid")
			assert(button(c, "start") and button(c, "go", "sets"), "another page than before")
		end
	end,

	["somebody new is led from the main menu to their first room and first sale"] = function()
		local c = clicker.new(3, 1366, 768, "home")
		local mine = c.m.client("InventoryClient")
		press(c, "back")
		c:wait(3)
		local function told(title: string): boolean
			for _, front in c:front() do
				for _, element in front.sheet do
					if element.text == title then
						return true
					end
				end
			end
			return false
		end
		assert(not told("Raids don't work on a phone yet"))
		local room = button(c, "room")
		assert(room and room.action.arg == "door", "no first room")
		press(c, "room", "door")
		c:wait(1)
		assert(c:where() == "hideout" and button(c, "build", "door"), "its panel isn't open")
		press(c, "build", "door")
		c:wait(1)
		press(c, "go", "raid")
		c:wait(2)
		assert(button(c, "room") == nil, "it is being built")
		local shop = assert(button(c, "shop"), "nothing to sell")
		press(c, "shop", shop.action.arg)
		c:wait(1)
		assert(c:where() == "traders", c:where())
		press(c, "sell")
		c:wait(1)
		for _, placed in mine.stash().grids[1] do
			assert(placed.item.id ~= "gold_chain", "one is left")
		end
		press(c, "go", "raid")
		c:wait(2)
		assert(button(c, "shop") == nil and button(c, "room") == nil, "still told to")
	end,

	["what is worn is kept as a set and goes on again from its page"] = function()
		local c = lobby(1920, 1080)
		local mine = c.m.client("InventoryClient")
		press(c, "back")
		press(c, "go", "stash")
		press(c, "tab", "Sets")
		c:wait(0.5)
		assert(c:where() == "sets", c:where())
		press(c, "save")
		c:wait(1)
		assert(button(c, "set", 1) and button(c, "wear", 1) == nil, "they have it on")
		-- Something off, over the page with the gear.
		press(c, "tab", "Gear")
		c:wait(0.5)
		local slot, item = next(mine.person().parts)
		for name, worn in mine.person().parts do
			if name == "backpack" or name == "rig" then
				slot, item = name, worn
			end
		end
		local moves = c.m.shared("Menu/InventoryMoves")
		local ask = moves.quick(mine.roots(), mine.person().uid, mine.person().uid, item, mine.stash().uid)
		assert(ask and ask.problem == nil, "it can't go into the stash")
		mine.ask(ask.name, table.unpack(ask.args, 1, 5))
		c:wait(1)
		assert(mine.person().parts[slot] == nil, `{slot} is still on`)
		press(c, "tab", "Sets")
		c:wait(1)
		press(c, "wear", 1)
		c:wait(1)
		assert(mine.person().parts[slot].id == item.id, `{slot} isn't on again`)
		press(c, "forget", 1)
		c:wait(0.2)
		assert(button(c, "set", 1), "gone with one click")
		press(c, "forget", 1)
		c:wait(3)
		assert(button(c, "set", 1) == nil)
	end,

	["a trader writes, and the letter leads to the quest"] = harness.story(function()
		local c = lobby(1920, 1080)
		press(c, "back")
		c:wait(3)
		local mail = c.m.client("MailScreen")
		local before = mail.unread()
		assert(before > 0, "nobody wrote")
		press(c, "go", "messages")
		assert(mail.unread() < before, "nothing was read by opening it")
		local function letter(): boolean
			for _, each in c:buttons() do
				if each.action.name == "quest" and string.find(each.action.arg, "_") then
					c:click(each)
					return true
				end
			end
			return false
		end
		for _, who in { "quartermaster", "ilse", "tinker", "broker" } do
			if button(c, "who", who) then
				press(c, "who", who)
			end
			if letter() then
				break
			end
		end
		assert(c.at == "quests", `{c.at} is open and not the quests`)
	end),

	["the handbook leads to the trader and to the market"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		press(c, "go", "handbook")
		press(c, "shelf", 2)
		local item = button(c, "want").action.arg
		press(c, "offers", item)
		assert(c.at == "market" and button(c, "shelf", "part"), "gun parts aren't on the market")
		press(c, "go", "handbook")
		assert(button(c, "want", item), "it forgot where one was")
		local shop = assert(button(c, "shop"), "nobody sells it")
		c:click(shop)
		c:wait(0.5)
		assert(c.at == "traders" and button(c, "buy"), "nothing is picked")
	end,

	["who is hurt is told so in the menu and on the health tab"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		local amber = harness.shared("Menu/Look").amber
		local function count(right: (e: any) -> boolean): number
			local found = 0
			for _, shown in c:front() do
				for _, e in shown.sheet do
					found += if right(e) then 1 else 0
				end
			end
			return found
		end
		local function told(e: any): boolean
			return e.text == "Injured"
		end
		local function dot(e: any): boolean
			return e.fill ~= nil
				and table.concat(e.fill, " ") == table.concat(amber, " ")
				and e.y < 40
				and e.w == e.h
		end
		local function hurt(share: number?)
			local parts = if share then { head = { share = share } } else {}
			c.m.hear("Injuries", { at = c.world.workspace:GetServerTimeNow(), parts = parts }, 1)
			c:wait(0.2)
		end
		hurt()
		assert(count(told) == 0)
		hurt(0.4)
		assert(count(told) > 0)
		press(c, "go", "stash")
		c:wait(0.3)
		assert(count(dot) > 0, "no dot on the tab")
		press(c, "tab", "Health")
		c:wait(0.3)
		assert(count(dot) == 0, "the open tab still has its dot")
	end,

	["somebody who comes home hurt is asked right away, once"] = function()
		local c = clicker.new(5, 1920, 1080, "hurt")
		assert(button(c, "treat") == nil, "over the page for beginners")
		press(c, "back")
		c:wait(0.3)
		assert(button(c, "treat", "head") and button(c, "treat", "leftArm"), "nobody asks")
		press(c, "treat", "head")
		c:wait(0.5)
		assert(button(c, "treat", "head") == nil and button(c, "treat", "leftArm"))
		assert(next(c.data.injuries.parts) == "leftArm")
		press(c, "go", "raid")
		c:wait(0.3)
		assert(button(c, "treat", "leftArm") == nil and button(c, "go", "stash"), "asked twice")
	end,

	["traders open with all of them, and back leads there again"] = harness.story(function()
		local c = lobby(1920, 1080)
		press(c, "back")
		press(c, "go", "traders")
		for _, id in { "quartermaster", "ilse", "tinker", "broker" } do
			assert(button(c, "trader", id) and button(c, "quest", id), id)
		end
		press(c, "trader", "tinker")
		assert(button(c, "mode") and button(c, "trader", "ilse"), "not at the table")
		press(c, "all")
		assert(button(c, "quest", "tinker") and button(c, "mode") == nil)
		press(c, "quest", "ilse")
		assert(c.at == "quests")
		local screen = c.m.client("TraderScreen")
		screen.open(nil)
		assert(not screen.back(), "from there it goes to the menu")
		screen.click({ name = "trader", arg = "ilse" })
		assert(screen.keeper() == "ilse" and screen.back() and screen.keeper() == nil)
		screen.open("ilse/")
		assert(not screen.back(), "one never saw them all")
	end),

	["a finger on a key in the settings doesn't lock the page"] = function()
		local c = lobby(844, 390)
		press(c, "back")
		press(c, "go", "settings")
		press(c, "tab", "keys")
		press(c, "key")
		press(c, "tab", "game")
		local settings = c.m.client("Settings")
		local before = settings.get().mouse
		for _, each in c:buttons() do
			if each.action.name == "set" and each.action.arg.id == "mouse" then
				if each.action.arg.value ~= before then
					c:click(each)
					break
				end
			end
		end
		assert(settings.get().mouse ~= before, "nothing can be changed any more")
	end,

	["from the countdown to the street nothing of an empty map is seen"] = function()
		local m = clicker.raid(1920, 1080)
		wait(m, 1)
		local gui = m.player.PlayerGui
		local function says(words: string): boolean
			for _, thing in gui.Raid:GetDescendants() do
				if thing:IsA("TextLabel") and thing.Visible and string.find(thing.Text, words, 1, true) then
					return true
				end
			end
			return false
		end
		local function dark(): boolean
			return gui.Curtain.Enabled
				and gui.Curtain:FindFirstChildOfClass("Frame").BackgroundTransparency < 0.01
		end
		local state: any = { phase = "waiting", exits = {}, squad = { 1 }, here = 2, expected = 2 }
		m.player.Character:Destroy()
		m.player.Character = nil
		state.startsAt, state.at = m.workspace:GetServerTimeNow() + 3, roblox.Vector3.new(0, 3, 0)
		m.hear("RaidState", state)
		wait(m, 1)
		assert(says("Going in") and says("0:02"))
		wait(m, 2)
		m.hear(
			"RaidState",
			{ phase = "running", exits = {}, squad = { 1 }, here = 2, expected = 2, endsAt = m.now + 900 }
		)
		for _ = 1, 30 do
			m.step(1 / 30)
			assert(dark(), "an empty map")
			assert(says("LOWER TOWN"), "the black is empty")
			assert(not says("14:5") and not says("15:00"), "the clock stands on the black")
		end
		assert(not says("Getting the street"))
		wait(m, 8)
		assert(dark() and says("longer than usual"), "black, and nobody says why")
		clicker.body(m)
		m.step(1 / 30)
		assert(dark())
		-- Nothing was left to come: only until the gun is in the hands.
		local black = 0
		while m.client("Input").shut() and black < 10 do
			m.step(1 / 30)
			black += 1 / 30
			local titles = 0
			for _, thing in gui.Raid:GetDescendants() do
				if thing:IsA("TextLabel") and thing.Visible and thing.Text == "LOWER TOWN" then
					titles += 1
				end
			end
			assert(titles == 1, "where one is stands there twice")
		end
		assert(black > 0.5 and black < 2.2, `black for {black} s though all was here`)
		wait(m, 6)
		assert(not gui.Curtain.Enabled and not m.client("Input").shut(), "it never opens")
		assert(not says("Getting the street"))
	end,

	["one click puts all that is in the backpack in the stash, as far as it fits"] = function()
		local c = clicker.new(5, 1920, 1080, "some")
		c:wait(1)
		if c:where() == "intro" then
			press(c, "back")
			c:wait(1)
		end
		local server = c.world.load("InventoryServer")
		local person, stash = server.person(c.player), c.world.saved.player_1.stash
		local function things(): number
			local n = 0
			for _, root in { person, stash } do
				Inventory.walk(root, function(item)
					n += Inventory.count(item)
					return false
				end)
			end
			return n
		end
		person.parts.backpack = Inventory.new("daypack", "pack1")
		for i, id in { "car_battery", "pliers", "bandage", "electric_motor" } do
			local item = Inventory.new(id, `brought{i}`)
			assert(Inventory.add(person.parts.backpack, item) == nil, id)
		end
		server.touched(c.player)
		local before = things()
		press(c, "go", "stash")
		c:wait(1)
		local function name(): any
			for _, thing in c.m.player.PlayerGui.Inventory:GetDescendants() do
				if thing:IsA("TextLabel") and thing.Visible and thing.Text == "All to the stash" then
					return thing
				end
			end
			return nil
		end
		local function tap()
			local there = assert(name(), "no such words")
			local middle = there.AbsolutePosition + there.AbsoluteSize / 2
			c.m.move(middle.X, middle.Y)
			c:step()
			c.m.down()
			c:step()
			c.m.up()
		end
		tap()
		c:wait(1)
		assert(Inventory.bare(person.parts.backpack), "something stayed")
		assert(Inventory.find(stash, "brought1") and things() == before)
		assert(name() == nil, "nothing is left to put away")
		-- A full stash takes what it can, and says so.
		for i = 1, 900 do
			if Inventory.add(stash, Inventory.new("car_battery", `full{i}`)) then
				break
			end
		end
		for i, id in { "car_battery", "pliers" } do
			assert(Inventory.add(person.parts.backpack, Inventory.new(id, `again{i}`)) == nil)
		end
		server.touched(c.player)
		c:wait(1)
		before = things()
		tap()
		c:wait(1)
		assert(Inventory.find(person, "again1") and things() == before, "lost with a full stash")
	end,

	["an empty gun says that the ammo is in the backpack, until it's within reach"] = function()
		local m = clicker.raid(1920, 1080, true)
		wait(m, 9)
		local function says(words: string): boolean
			for _, thing in m.player.PlayerGui.Raid:GetDescendants() do
				if thing:IsA("TextLabel") and thing.Visible and string.find(thing.Text, words, 1, true) then
					return true
				end
			end
			return false
		end
		local server = m.world.load("InventoryServer")
		local person = server.person(m.me)
		local guns = m.client("GunController")
		assert(guns.current(), "no gun in the hands")
		local gun = Inventory.find(person, guns.uid()).item
		gun.parts.magazine.rounds, gun.chamber = {}, nil
		local full
		for _, holder in { person, person.parts.rig } do
			for _, grid in holder.grids or {} do
				for i = #grid, 1, -1 do
					local def = Items.get(grid[i].item.id)
					if def.magazine or def.ammo then
						full = if def.magazine then grid[i].item else full
						table.remove(grid, i)
					end
				end
			end
		end
		person.parts.backpack = Inventory.new("daypack", "pack1")
		assert(full and Inventory.add(person.parts.backpack, full) == nil)
		server.touched(m.me)
		wait(m, 1)
		assert(says("out of the backpack"), "pressing R does nothing, and nobody says why")
		assert(Inventory.remove(person, full.uid))
		assert(Inventory.add(person.parts.rig or person, full) == nil)
		server.touched(m.me)
		wait(m, 1)
		assert(not says("out of the backpack") and says("Reload"))
	end,

	["a raid is given up with two clicks in the settings, not with one"] = function()
		local c = clicker.fighter(1, 1920, 1080)
		c:wait(9)
		local function quit()
			for _, button in c:buttons() do
				if button.action.name == "quit" then
					c:click(button)
					c:wait(0.5)
					return
				end
			end
			error("no such button")
		end
		c.m.key("P")
		c:wait(0.5)
		quit()
		assert(string.find(c:state(), "Sure?", 1, true) and c.world.last(c.player, "RaidResult") == nil)
		c:wait(6) -- too long ago, it asks again
		quit()
		assert(c.world.last(c.player, "RaidResult") == nil)
		quit()
		c:wait(3)
		assert(c.world.last(c.player, "RaidResult")[1].gaveUp)
		assert(string.find(c:state(), "You gave up", 1, true), c:state())
	end,

	["settings stay, a page is put back by itself, and a weak laptop starts low"] = function()
		local m = clicker.raid(1920, 1080)
		wait(m, 1)
		local Settings, Speed = m.client("Settings"), m.client("Speed")
		assert(Speed.level() == 2, "a weak one would stutter first")
		local saved = m.shared("Settings")
			.clean({ found = 1, mouse = 0.5, fov = 80, keys = { interact = "X", check = "F" } })
		m.hear("Settings", saved)
		assert(Speed.level() == 1 and Settings.get().mouse == 0.5)
		Settings.reset(m.shared("Menu/SettingsLayout").on("game"))
		local now = Settings.get()
		assert(now.mouse == 1 and now.fov == 80 and now.keys.interact == "X" and now.found == 1)
		Settings.reset(m.shared("Menu/SettingsLayout").on("keys"))
		assert(next(Settings.get().keys) == nil and Settings.get().fov == 80)
	end,

	["why a raid sent them back is still there once the loading screen is gone"] = function()
		local c = clicker.new(3, 1920, 1080, "some")
		press(c, "back")
		local first = c.m.game:GetService("ReplicatedFirst")
		local function told(): boolean
			return string.find(c:state(), "That raid is over", 1, true) ~= nil
		end
		first:SetAttribute("Ready", nil)
		c.m.hear("LobbyNo", "That raid is over")
		c:wait(10)
		first:SetAttribute("Ready", true)
		c:wait(5)
		assert(told(), "gone before anybody could read it")
		c:wait(4)
		assert(not told())
	end,

	["with a controller everything in a raid has its button"] = function()
		local m = clicker.raid(1920, 1080)
		wait(m, 8)
		local Input, seen = m.client("Input"), {} :: { string }
		for _, action in
			{
				"crouch",
				"prone",
				"reload",
				"check",
				"lamps",
				"heal",
				"point",
				"mode",
				"inventory",
				"zoomIn",
				"interact",
			}
		do
			Input.onPressed(action, function()
				table.insert(seen, action)
			end)
		end
		local function only(...: string)
			local wanted = table.concat({ ... }, " ")
			assert(table.concat(seen, " ") == wanted, `{table.concat(seen, " ")}, not {wanted}`)
			table.clear(seen)
		end
		m.push("ButtonB")
		only("crouch")
		m.hold("ButtonB")
		wait(m, 0.6)
		m.letGo("ButtonB")
		only("prone")
		m.push("DPadUp")
		only("heal")
		m.hold("ButtonL1")
		m.push("DPadUp")
		m.push("ButtonA")
		m.letGo("ButtonL1")
		only("lamps")
		-- Aiming: the pad leans and turns the sight, and lets go of it with the gun.
		m.hold("ButtonL2")
		assert(Input.held("aim"))
		m.push("DPadRight")
		assert(Input.held("leanRight") and not Input.held("leanLeft"))
		m.push("DPadUp")
		only("zoomIn")
		m.hold("ButtonL3")
		assert(Input.held("sprint") and Input.held("leanRight"), "holding the breath")
		m.letGo("ButtonL3")
		assert(not Input.held("sprint"))
		m.letGo("ButtonL2")
		assert(not Input.held("aim") and not Input.held("leanRight"), "nothing would stop it")
		-- Its battery is empty in the middle of a burst.
		m.hold("ButtonR2")
		m.push("ButtonL3")
		assert(Input.held("fire") and Input.held("sprint"))
		m.service("UserInputService").GamepadDisconnected.fire()
		assert(not Input.held("fire") and not Input.held("sprint"), "nobody holds it any more")
		m.letGo("ButtonR2")
		-- Running goes on until the stick is let go.
		local Enum = roblox.Enum
		m.sticks = { { KeyCode = Enum.KeyCode.Thumbstick1, Position = roblox.Vector3.new(0, 1, 0) } }
		m.push("ButtonL3")
		wait(m, 1)
		assert(Input.held("sprint"))
		m.sticks = nil
		wait(m, 0.1)
		assert(not Input.held("sprint"))
		-- The right stick looks, slower through a strong scope.
		local camera = m.workspace.CurrentCamera
		local function turned(times: number): number
			local before = camera.CFrame.LookVector
			m.client("Settings").look(1 / times, 1, times)
			m.client("Stick").step(camera, 0.1)
			return math.acos(math.clamp(before:Dot(camera.CFrame.LookVector), -1, 1))
		end
		m.sticks = { { KeyCode = Enum.KeyCode.Thumbstick2, Position = roblox.Vector3.new(1, 0, 0) } }
		local bare = turned(1)
		assert(bare > 0.1 and bare / turned(8) > 6)
		m.sticks = nil
		-- The gear: the triggers turn its tabs, B closes it.
		m.push("ButtonSelect")
		wait(m, 0.5)
		only("inventory")
		assert(m.player.PlayerGui.Inventory.Enabled and m.pad)
		m.push("ButtonR2")
		wait(m, 0.2)
		m.push("ButtonB")
		wait(m, 0.2)
		assert(not m.player.PlayerGui.Inventory.Enabled and m.pad == nil)
		only()
	end,

	["with a controller the triggers turn the pages of the main menu"] = function()
		local c = clicker.new(3, 1920, 1080, "some")
		press(c, "back")
		local seen = {}
		for _ = 1, 8 do
			c.m.push("ButtonR2")
			c:wait(0.6)
			seen[c:where()] = true
		end
		for _, page in { "menu", "gear", "traders", "guns", "hideout", "market" } do
			assert(seen[page], `never at {page}`)
		end
		c:check()
	end,

	["no menu opens under the end of a raid"] = function()
		local m = clicker.raid(1920, 1080)
		wait(m, 1)
		local gui = m.player.PlayerGui
		local function open(): boolean
			return gui.Inventory.Enabled or gui.Settings.Enabled or m.client("Input").inMenu()
		end
		for _, outcome in { "missing", "extracted" } do
			for _ = 1, 200 do -- keys do nothing until the raid is seen
				if not m.client("Input").shut() then
					break
				end
				wait(m, 0.1)
			end
			m.key("P")
			wait(m, 0.1)
			assert(open(), "settings open in a raid")
			m.hear("RaidResult", {
				outcome = outcome,
				time = 600,
				players = 5,
				enemies = 9,
				kills = {},
				found = 0,
				haul = {},
				backAt = m.now + 60,
				mates = 0,
			})
			wait(m, 6)
			for _, key in { "Tab", "P", "M" } do
				m.key(key)
				wait(m, 0.1)
				assert(not open(), `{key} opens something`)
			end
			-- And the next raid is as before.
			m.hear("RaidState", {
				phase = "running",
				exits = {},
				squad = {},
				here = 1,
				expected = 1,
				endsAt = m.now + 1000,
				startedAt = m.now,
			})
			wait(m, 0.2)
			assert(m.camera.CameraType.Name == "Custom" and m.camera.FieldOfView == 70)
			m.key("Tab")
			wait(m, 0.1)
			assert(open())
			m.key("Tab")
			wait(m, 0.1)
			assert(not open())
		end
	end,

	["the rooms of the menus stay where they are, so their lamps shine at once"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		c:wait(12)
		local space = c.m.workspace
		local function rooms(): (number, Instance?)
			local count = 0
			for _, thing in space:GetChildren() do
				count += if thing.Name == "MenuPlace" then 1 else 0
			end
			return count, space:FindFirstChild("GunBuilding")
		end
		local many, workshop = rooms()
		assert(many == 5 and workshop, `{many} rooms`)
		local before = space.CurrentCamera.CFrame.Position
		press(c, "go", "guns")
		c:wait(0.5)
		assert(select(2, rooms()) == workshop, "the workshop was built anew")
		assert((space.CurrentCamera.CFrame.Position - before).Magnitude < 60, "too far away")
		press(c, "go", "traders")
		c:wait(0.5)
		assert(rooms() == 5 and select(2, rooms()) == workshop)
		assert((space.CurrentCamera.CFrame.Position - before).Magnitude < 90, "too far away")
		press(c, "go", "hideout")
		c:wait(0.5)
		c:wait(2)
		assert(rooms() == 5, "put away")
		local eye = space.CurrentCamera.CFrame
		local reach = math.tan(math.rad(c.m.shared("Hideout/View").FIELD / 2)) * 2.4 -- to the side of the widest screen
		for _, room in space:GetChildren() do
			if room.Name == "MenuPlace" then
				for _, part in room:GetDescendants() do
					if part:IsA("BasePart") then
						local at = eye:PointToObjectSpace(part.CFrame.Position)
						assert(
							at.Z > 0 or math.abs(at.X) > -at.Z * reach + 5,
							`{part.Name} hangs before the hideout`
						)
						assert(not part.CastShadow, `{part.Name} throws a shadow on it`)
					end
				end
			end
		end
		assert((eye.Position - before).Magnitude < 90, "too far away")
		press(c, "go", "raid")
		c:wait(0.7) -- not the 1.5 seconds lamps need
		assert(c.m.client("MenuPlace").lit(), "dark after the hideout")
	end,

	["the soldier stays dressed while the map is picked"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		c:wait(4)
		local function worst(): (number, number)
			local figure = c.m.workspace.MenuPlace:FindFirstChild("Figure")
			assert(figure, "taken out of the world, its surfaces go with it")
			local least, most = 1, 0
			for _, part in figure:GetChildren() do
				least = math.min(least, part.LocalTransparencyModifier)
				most = math.max(most, part.LocalTransparencyModifier)
			end
			return least, most
		end
		c.m.client("MenuPlace").frame(0.1, c.m.shared("Menu/Set").MENU, true)
		assert(worst() > 0.9, "seen behind the map")
		c:step(1 / 60)
		local _, most = worst()
		assert(most == 0, "still clear")
	end,

	["every trader stands there in the light once the list of them was read"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		press(c, "go", "traders")
		local place, traders = c.m.client("MenuPlace"), c.m.shared("Traders").list
		c:wait(6)
		for _, trader in traders do
			press(c, "trader", trader.id)
			c:step(1 / 60)
			c:step(1 / 60)
			assert(place.lit() and place.clear(), `{trader.id} is in the dark`)
			press(c, "all")
		end
		press(c, "go", "raid")
		c:step(1 / 60)
		c:step(1 / 60)
		assert(place.lit() and place.clear(), "the main menu is dark after them")
	end,

	["nothing of the main menu shines through the character's pages"] = function()
		local c = lobby(1920, 1080)
		press(c, "back")
		c.m.workspace:SetAttribute("Chart", "station_street")
		press(c, "go", "stash")
		for _, tab in { "Health", "Map", "Gear" } do
			press(c, "tab", tab)
			c:wait(0.3)
			for _, shown in c:front() do
				if shown.gui ~= "Inventory" then
					for _, e in shown.sheet do
						assert(e.text ~= "ENTER THE RAID" and e.text ~= "GREYLINE", tab)
					end
				end
			end
		end
	end,

	["one press treats all wounds, says where, and a shot is seen over an open bag"] = function()
		local m = clicker.raid(1920, 1080)
		wait(m, 8)
		local health, inventory = m.world.load("Health"), m.world.load("InventoryServer")
		local Inventory = harness.shared("Inventory")
		local Body = harness.shared("Health/Body")
		local person = inventory.person(m.me)
		local all: { string } = {}
		Inventory.walk(person, function(item: any)
			if harness.shared("Items").get(item.id) and harness.shared("Items").get(item.id).medical then
				table.insert(all, item.uid)
			end
			return false
		end)
		for _, id in all do
			Inventory.remove(person, id)
		end
		local client, said = m.client("Health"), m.client("Said").get
		local body = Body.new()
		body.parts.leftLeg.light, body.parts.rightArm.light = true, true
		health.setBody(m.me.Character, body)
		inventory.touched(m.me)
		wait(m, 0.5)
		m.key("H")
		assert(said().text == "You have nothing that stops the bleeding")
		wait(m, 4)
		assert(said() == nil)
		m.hear("InventoryNo", "pick", "space") -- taken from the ground, with no page open
		assert(said().text == "No room in your bags")
		person.parts.backpack = Inventory.new("@crate", "pack")
		for i = 1, 3 do
			assert(Inventory.add(person.parts.backpack, Inventory.new("bandage", `b{i}`)) == nil)
		end
		inventory.touched(m.me)
		wait(m, 0.5)
		m.key("H")
		wait(m, 0.5)
		local first = client.using().name
		assert(string.find(first, "Field bandage on your ", 1, true), first)
		wait(m, 3.5)
		local second = client.using()
		assert(second and second.name ~= first, "it stops after one")
		wait(m, 4)
		assert(client.using() == nil and not Body.bleeding(health.body(m.me.Character)))
		-- Over an open bag the edge lights up, and goes again.
		local gui = m.player.PlayerGui["Shot at"]
		local function lit(): boolean
			for _, strip in gui:GetChildren() do
				if strip.BackgroundTransparency < 0.95 then
					return true
				end
			end
			return false
		end
		local function shot()
			m.hear("HealthState", health.body(m.me.Character), 25, roblox.Vector3.new(1, 0, 0))
			wait(m, 0.1)
		end
		shot()
		assert(not lit(), "the dark edge is enough")
		wait(m, 2)
		m.key("Tab")
		wait(m, 0.2)
		shot()
		assert(lit())
		wait(m, 3)
		assert(not lit())
	end,
}
