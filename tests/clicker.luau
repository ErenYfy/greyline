--!strict
-- Somebody who clicks through the whole lobby at random, on the real client and
-- the real server: every page, every button, keys at the wrong moment. It looks
-- at what is on the screen after each step.
local fs = require("@lune/fs")
local arena = require("./arena")
local harness = require("./harness")
local machine = require("./machine")
local Server = require("./server")
local roblox = require("@lune/roblox")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Levels = harness.shared("Progress/Levels")
local Look = harness.shared("Menu/Look")
local Hideout = harness.shared("Hideout")
local Zoom = harness.shared("Menu/Zoom")

local clicker = {}
clicker.__index = clicker

local FRAME = 1 / 30
local KEYS =
	{ "Tab", "Escape", "F", "Q", "E", "C", "M", "R", "X", "I", "Backspace", "Four", "Five", "O", "B", "J" }
local PAGES = {
	create = "CreateScreen",
	guns = "GunsmithScreen",
	handbook = "HandbookScreen",
	hideout = "HideoutScreen",
	insurance = "InsuranceScreen",
	intro = "IntroScreen",
	market = "MarketScreen",
	messages = "MailScreen",
	player = "PlayerScreen",
	quests = "QuestScreen",
	sets = "SetsScreen",
	settings = "SettingsScreen",
	traders = "TraderScreen",
	uniform = "UniformScreen",
}
local PHONE = 500 -- a screen lower than this is touched
local EDGE = 1 -- pixel that rounding may cost

-- How much somebody owns.
export type Save = "new" | "first" | "some" | "full" | "poor" | "home" | "hurt" -- just back from a raid

local function fill(data: any, save: Save, random: () -> number, now: number)
	local ids = {}
	for _, def in Items.list do
		if not def.hidden and string.sub(def.id, 1, 1) ~= "@" then
			table.insert(ids, def.id)
		end
	end
	table.sort(ids)
	local count = 0
	local function item(id: string): any
		count += 1
		local made = Inventory.new(id, `own_{count}`)
		local stack = Items.get(id).stack
		if stack and stack > 1 then
			made.count = 1 + math.floor(random() * stack)
		end
		return made
	end
	if save == "poor" then
		for _, placed in table.clone(data.stash.grids[1]) do
			Inventory.remove(data.stash, placed.item.uid)
		end
		return
	end
	if save == "home" then
		-- New, and back from the first raids with things to sell and for the main door.
		data.progress.xp = 400
		for _, id in { "gold_chain", "gold_chain", "gold_chain", "bolts_box", "wrench_adjust" } do
			local made = item(id)
			made.found, made.count = true, nil
			assert(Inventory.add(data.stash, made) == nil)
		end
		return
	end
	if save == "hurt" then
		data.injuries = { at = now, parts = { head = { share = 0.4 }, leftArm = { share = 0.5 } } }
	end
	data.progress.xp = Levels.start(if save == "full" then 40 else 12)
	for _ = 1, 6 do
		local marks = item("marks")
		marks.count = Items.get("marks").stack
		Inventory.add(data.stash, marks)
	end
	local misses = 0
	while misses < (if save == "full" then 60 else 1) and #ids > 0 and count < 400 do
		if not Inventory.add(data.stash, item(ids[1 + math.floor(random() * #ids)])) then
			misses += 1
		end
	end
	for i = 1, if save == "full" then 14 else 2 do
		local things = {}
		for _ = 1, 1 + math.floor(random() * 6) do
			table.insert(things, item(ids[1 + math.floor(random() * #ids)]))
		end
		table.insert(data.parcels, {
			id = `parcel{i}`,
			from = ({ "insurance", "market", "drifter", "stash" })[1 + i % 4],
			at = now + (i % 3 - 1) * 4000,
			till = now + 90000,
			items = things,
		})
	end
	if save == "full" then
		for _, room in Hideout.list do
			data.hideout.rooms[room.id] = #room.steps
		end
		data.hideout.fuel = 100
	end
end

-- Keeps what is drawn, from now on.
function clicker.watch(self: any)
	local m = self.m
	local view = m.client("SheetView")
	local draw = view.draw
	view.draw = function(sheetView: any, sheet: any, hover: any)
		local parent = sheetView.parent
		self.sheets[parent] = { sheet = sheet, at = m.now }
		return draw(sheetView, sheet, hover)
	end
end

function clicker.new(seed: number, width: number, height: number, save: Save, models: any?): any
	math.randomseed(seed)
	local random = arena.random(seed)
	local world = Server.new()
	world.boot({}, "hideout")
	world.frame = FRAME
	local player = world.join(1)
	world.pass(1)
	local data = assert(world.saved.player_1, "no save")
	if save ~= "new" then
		data.soldier = {
			name = "Wolfram Maximilian",
			look = harness.shared("Wear/Looks").write(harness.shared("Wear/Looks").DEFAULT),
		}
		if save ~= "first" then -- who has only just made their soldier
			fill(data, save, random, world.workspace:GetServerTimeNow())
		end
	end
	world.quit(player)
	world.pass(1)
	player = world.join(1)
	world.pass(0.2)
	local m = machine.new({ width = width, height = height, world = world, me = player, models = models })
	local self: any = setmetatable({
		m = m,
		world = world,
		player = player,
		data = world.saved.player_1,
		random = random,
		missed = {}, -- what neither finger nor mouse could reach
		sheets = {}, -- by gui: what was drawn last
		found = {} :: { [string]: { count: number, first: string } },
		doubts = {} :: { [string]: { count: number, first: string } },
		log = {} :: { string },
		covered = {} :: { [string]: number },
	}, clicker)

	self:watch()
	for page, name in PAGES do
		local screen = m.client(name)
		local solve = screen.solve
		screen.solve = function(...)
			self.solved = page
			return solve(...)
		end
	end
	m.game:GetService("ReplicatedFirst"):SetAttribute("Place", "hideout")
	m.game:GetService("ReplicatedFirst"):SetAttribute("Ready", true)
	for name in string.gmatch(fs.readFile("src/hideout/client/init.client.luau"), "Client%.(%w+)%)%.start") do
		m.client(name).start()
	end
	self:dress()
	self:wait(3)
	return self
end

-- The dressed soldier the lobby's server has for them.
function clicker.dress(self: any)
	local m = self.m
	local folder = m.storage:FindFirstChild("Mannequins") or m.make("Folder", "Mannequins", m.storage)
	local old = folder:FindFirstChild("1")
	if old then
		old:Destroy()
	end
	local model = m.make("Model", "1")
	local Soldier = m.shared("Wear/Soldier")
	for name, size in Soldier.SIZES do
		local part = m.make("Part", name, model)
		part.Size, part.CFrame = size, roblox.CFrame.new(Soldier.STANDING[name])
	end
	local ids = { "uniform_field_wood" }
	for _, item in self.data.person.parts or {} do
		table.insert(ids, item.id)
	end
	model:SetAttribute("Worn", m.shared("Wear/Worn").write(ids))
	model:AddTag("Soldier")
	model.Parent = folder
end

-- `doubt` is for what a person has to judge: a chosen tab that does nothing when
-- it's clicked again, a tile that scrolled half under the bar below.
function clicker.note(self: any, what: string, doubt: boolean?)
	local list = if doubt then self.doubts else self.found
	local known = list[what]
	if known then
		known.count += 1
		return
	end
	local log = {}
	for i = math.max(1, #self.log - 7), #self.log do
		table.insert(log, self.log[i])
	end
	list[what] = { count = 1, first = table.concat(log, " > ") }
end

local function plain(text: string): string
	return (string.gsub(string.gsub(text, "%d+", "#"), "own_%w+", "own"))
end

-- What is on the screen now, front to back: { gui, sheet, x, y } with x and y
-- where the sheet's corner is.
function clicker.front(self: any): { any }
	local list = {}
	for parent, last in self.sheets do
		local gui = if parent.ClassName == "ScreenGui"
			then parent
			else parent:FindFirstAncestorOfClass("ScreenGui")
		if gui == nil or not gui.Enabled or #last.sheet == 0 then
			continue
		end
		local up, seen = parent, true
		while up and up ~= gui do
			seen = seen and up.Visible
			up = up.Parent
		end
		if seen then
			local at = parent.AbsolutePosition
			table.insert(list, {
				gui = gui.Name,
				order = gui.DisplayOrder * 1000 + (if parent == gui then 1 else parent.ZIndex or 1),
				sheet = last.sheet,
				x = at.X,
				y = at.Y,
				w = parent.AbsoluteSize.X,
				h = parent.AbsoluteSize.Y,
			})
		end
	end
	table.sort(list, function(a: any, b: any)
		return a.order > b.order
	end)
	return list
end

function clicker.where(self: any): string
	if self.m.client("InventoryScreen").soldier() or self.m.player.PlayerGui.Inventory.Enabled then
		return "gear"
	end
	return self.at or "menu"
end

-- What a button is about, without what changes each time.
local function about(b: any): string
	local arg = b.action.arg
	if type(arg) == "table" then
		arg = `{arg.id or arg.key or arg.slot or ""} {arg.value or arg.to or arg.by or ""}`
	end
	return `{b.action.name} "{plain(b.text or tostring(arg))}"`
end

local function box(e: any): string
	return `{math.floor(e.x)},{math.floor(e.y)} {math.floor(e.w)}x{math.floor(e.h)}`
end

function clicker.check(self: any)
	local m = self.m
	local where = self:where()
	if m.player.PlayerGui.Inventory.Enabled and self.at then
		self:note(`the gear lies over the page {self.at}`)
	end
	local screen = `{m.width}x{m.height}`
	for _, shown in self:front() do
		local sheet, s = shown.sheet, 1
		if shown.gui == "Lobby" and #sheet > 0 then
			s = Zoom.scale(m.width, m.height)
		elseif shown.gui == "Inventory" then
			s = Zoom.scale(m.width, m.height)
		end
		local Sheet = harness.shared("Menu/Sheet")
		for i, e in sheet do
			local name = if e.action
				then `{e.action.name} "{e.text or e.picture or ""}"`
				else `"{e.text or ""}"`
			for _, key in { "x", "y", "w", "h" } do
				if e[key] ~= e[key] or math.abs(e[key]) > 1e5 then
					self:note(`{where}: {plain(name)} has {key} {e[key]}`)
				end
			end
			for _, word in { "nil", "nan", "table:", "inf" } do
				if e.text and string.find(` {e.text} `, `[^%a]{word}[^%a]`) then
					self:note(`{where}: says {e.text}`)
				end
			end
			local whole = shown.gui ~= "Inventory" and (e.action or e.text) and e.within == nil
			if
				whole
				and (e.x < -EDGE or e.y < -EDGE or e.x + e.w > shown.w + EDGE or e.y + e.h > shown.h + EDGE)
			then
				if
					e.action
					or e.x > shown.w
					or e.y > shown.h
					or e.x + e.w < 0
					or e.y + e.h < 0
					or e.align ~= "left"
				then
					self:note(`{where} {screen}: {plain(name)} off the page ({box(e)})`, true)
				end
			end
			if
				e.action
				and (e.within == nil or (e.y + e.h / 2 >= e.within.top and e.y + e.h / 2 < e.within.bottom))
			then
				local _, at = Sheet.at(sheet, e.x + e.w / 2, e.y + e.h / 2)
				if at ~= i then
					local over = if at then sheet[at] else nil
					self:note(
						`{where} {screen}: {plain(name)} is covered by {if over
							then plain(over.action.name .. " " .. (over.text or ""))
							else "something"}`,
						true
					)
				end
			end
			if e.text and e.look and e.text ~= "" and not e.spaced then
				local wide = Look.width(e.text, (e.size or 14) / s, s)
				if wide > (e.w - (e.inset or 0) * 2) * 1.12 + 2 and not e.turn then
					self:note(
						`{where} {screen}: "{e.text}" is cut ({math.floor(wide)} in {math.floor(e.w)})`,
						true
					)
				end
			end
		end
	end
	if m.client("HideoutScreen").free() then
		return
	end
	local mouse = m.service("UserInputService")
	if mouse.MouseBehavior ~= roblox.Enum.MouseBehavior.Default then
		self:note(`{where}: the mouse is held`)
	end
	if not mouse.MouseIconEnabled and m.client("Input").device() == "mouse" then
		self:note(`{where}: no mouse to be seen`)
	end
end

function clicker.step(self: any, dt: number?)
	self.solved = nil
	self.m.step(dt or FRAME)
	self.at = self.solved
end

function clicker.wait(self: any, seconds: number)
	for _ = 1, math.ceil(seconds / FRAME) do
		self:step()
	end
end

-- Everything one can click now, where it is on the screen.
function clicker.buttons(self: any): { any }
	local list = {}
	local Sheet = harness.shared("Menu/Sheet")
	local gear = self.m.player.PlayerGui.Inventory.Enabled
	for _, shown in self:front() do
		if (shown.gui == "Inventory") ~= gear then
			continue
		end
		for i, e in shown.sheet do
			if e.action then
				local x, y = e.x + e.w / 2, e.y + e.h / 2
				local _, at = Sheet.at(shown.sheet, x, y)
				if at == i then
					table.insert(list, { action = e.action, text = e.text, x = shown.x + x, y = shown.y + y })
				end
			end
		end
	end
	return list
end

function clicker.state(self: any): string
	local words = {}
	for _, shown in self:front() do
		for _, e in shown.sheet do
			table.insert(
				words,
				`{e.text or ""}{e.picture or ""}{math.floor(e.x)} {math.floor(e.y)} {if e.fill
					then e.fill[1]
					else ""}{if e.colour then e.colour[1] else ""}{e.line and e.line[1] or ""}`
			)
		end
	end
	return table.concat(words, "|")
end

-- The same button after a finger or the mouse moved the page to where it is on the screen, or nil.
function clicker.near(self: any, button: any): any
	local m = self.m
	local wanted: any = button
	for _ = 1, 6 do
		if wanted == nil then
			return nil
		end
		local dx = math.clamp(wanted.x, 10, m.width - 10) - wanted.x
		local dy = math.clamp(wanted.y, 10, m.height - 10) - wanted.y
		if dx == 0 and dy == 0 then
			return wanted
		end
		dx, dy = math.clamp(dx, -m.width / 2, m.width / 2), math.clamp(dy, -m.height / 2, m.height / 2)
		if m.height >= PHONE then
			-- The mouse waits at the edge.
			m.move(
				m.width / 2 - math.sign(dx) * (m.width / 2 - 1),
				m.height / 2 - math.sign(dy) * (m.height / 2 - 1)
			)
			self:wait(0.6)
		elseif math.abs(dx) > math.abs(dy) then
			m.touch(m.width / 2, m.height / 2, dx * 1.1, 0)
		else
			m.touch(m.width / 2, m.height / 2, 0, dy * 1.1)
		end
		self:step()
		local key, found = about(button), nil
		for _, b in self:buttons() do
			if about(b) == key and (type(b.action.arg) == "table" or b.action.arg == button.action.arg) then
				found = b
			end
		end
		wanted = found
	end
	return nil
end

-- Clicks one of them. On a phone it's a finger.
function clicker.click(self: any, wanted: any)
	local m = self.m
	local phone = m.height < PHONE
	local button = self:near(wanted)
	if button == nil then
		self.missed[`{self:where()} {about(wanted)}`] = true
		return
	end
	table.insert(self.log, `{self:where()}:{about(button)}`)
	if not phone then
		m.move(math.clamp(button.x, 0, m.width - 1), math.clamp(button.y, 0, m.height - 1))
		self:step()
	end
	local before, told = self:state(), #m.sent
	local where = self:where()
	if phone then
		m.touch(button.x, button.y)
	else
		m.down()
		self:step()
		m.up()
	end
	self:wait(0.4)
	local to = if button.action.name == "go" then button.action.arg else nil
	if to then
		to = if to == "raid" then "menu" elseif to == "stash" then "gear" else to
		if self:where() ~= to and self:where() ~= "create" and self:where() ~= "intro" then
			self:note(`{where}: go {to} ends at {self:where()}`)
		end
	end
	local on = button.x >= 0 and button.y >= 0 and button.x < m.width and button.y < m.height
	if on and #m.sent == told and self:state() == before and self:where() == where then
		self:note(`{where}: {about(button)} does nothing`, true)
	end
end

local ODD = {
	function(self: any) -- a key at a bad moment
		local key = KEYS[1 + math.floor(self.random() * #KEYS)]
		table.insert(self.log, `key {key}`)
		self.m.key(key)
	end,
	function(self: any) -- the wheel
		local m = self.m
		m.move(self.random() * m.width, self.random() * m.height)
		self:step()
		for _ = 1, 5 do
			m.wheel(if self.random() < 0.7 then -1 else 1)
			self:step()
		end
		table.insert(self.log, "wheel")
	end,
	function(self: any) -- a drag from anywhere to anywhere
		local m = self.m
		m.move(self.random() * m.width, self.random() * m.height)
		self:step()
		m.down(self.random() < 0.2)
		self:step()
		table.insert(self.log, "drag")
		for _ = 1, 3 do
			m.move(self.random() * m.width, self.random() * m.height)
			self:step()
			if self.random() < 0.15 then
				m.key("R")
			end
		end
		m.up()
		self:step()
		m.up(true)
	end,
	function(self: any) -- two clicks in one frame
		local list = self:buttons()
		table.insert(self.log, "double")
		for _ = 1, 2 do
			local b = list[1 + math.floor(self.random() * #list)]
			if b then
				self.m.move(b.x, b.y)
				self.m.down()
				self.m.up()
			end
		end
	end,
	function(self: any) -- gear comes anew, or is gone for a moment
		table.insert(self.log, "gear anew")
		local folder = self.m.storage.Mannequins
		local mine = folder:FindFirstChild("1")
		if mine and self.random() < 0.5 then
			mine:Destroy()
			self:wait(0.3)
		end
		self:dress()
	end,
	function(self: any) -- the window loses its focus
		table.insert(self.log, "focus")
		self.m.service("UserInputService").WindowFocusReleased.fire()
	end,
	function(self: any) -- a finger or a controller for once
		local m = self.m
		if self.random() < 0.5 then
			table.insert(self.log, "finger")
			m.touch(
				self.random() * m.width,
				self.random() * m.height,
				if self.random() < 0.5 then self.random() * 300 - 150 else nil,
				if self.random() < 0.5 then self.random() * 300 - 150 else nil
			)
		else
			local names = {
				"ButtonB",
				"ButtonA",
				"ButtonX",
				"ButtonY",
				"ButtonSelect",
				"ButtonL2",
				"ButtonR2",
				"DPadUp",
				"ButtonL1",
			}
			local name = names[1 + math.floor(self.random() * #names)]
			table.insert(self.log, name)
			m.push(name)
			self:step()
			m.push(name)
		end
		self:step()
	end,
	function(self: any) -- the window gets another size
		local m = self.m
		if self.resize then
			table.insert(self.log, "resize")
			local old = { m.width, m.height }
			m.width, m.height = 700 + math.floor(self.random() * 2000), 500 + math.floor(self.random() * 900)
			self:wait(0.3)
			m.width, m.height = old[1], old[2]
		end
	end,
}

function clicker.act(self: any)
	local list = self:buttons()
	if self.random() < 0.7 and #list > 0 then
		-- Rarely tried ones first.
		local best, least = nil, math.huge
		for _ = 1, 6 do
			local b = list[1 + math.floor(self.random() * #list)]
			local key = `{self:where()} {about(b)}`
			local n = self.covered[key] or 0
			if n < least then
				best, least = b, n
				b.key = key
			end
		end
		self.covered[best.key] = least + 1
		self:click(best)
	else
		ODD[1 + math.floor(self.random() * #ODD)](self)
		self:step()
	end
	self:check()
end

local V = roblox.Vector3
local BESIDE: { [string]: string } = { Outlook = "outlook", Arriving = "waiting" } -- what RaidHud tells them

-- Their body as the client sees it.
function clicker.body(m: any): any
	local old = m.player.Character
	if old then
		old:Destroy()
	end
	local model = m.make("Model", m.player.Name, m.workspace)
	local Soldier = m.shared("Wear/Soldier")
	for name, size in Soldier.SIZES do
		local part = m.make("Part", name, model)
		part.Size, part.CFrame = size, roblox.CFrame.new(Soldier.STANDING[name]) + V.new(0, 3, 0)
	end
	local root = m.make("Part", "HumanoidRootPart", model)
	root.Size, root.CFrame = V.new(2, 2, 1), roblox.CFrame.new(0, 3, 0)
	local humanoid = m.make("Humanoid", "Humanoid", model)
	humanoid.Health, humanoid.MaxHealth = 100, 100
	m.make("Animator", "Animator", humanoid)
	model.PrimaryPart = root
	m.player.Character = model
	m.player.CharacterAdded.fire(model)
	return model
end

-- A player in the middle of a raid: the machine, and the raid's server.
-- With `into` they come into a raid that runs already: its world, and who they are.
function clicker.raid(
	width: number,
	height: number,
	models: any?,
	before: ((m: any) -> ())?,
	into: { world: any, me: any }?
): any
	local world = if into then into.world else Server.new()
	if into == nil then
		world.boot({ Range = { build = function() end, hit = function() end } })
		world.frame = FRAME
	end
	local me = if into then into.me else world.join(1, V.new(0, 3, 0))
	if into == nil then
		world.pass(2)
	end
	local m = machine.new({ width = width, height = height, world = world, me = me, models = models })
	m.world, m.me = world, me
	if before then
		before(m)
	end
	clicker.body(m)
	m.game:GetService("ReplicatedFirst"):SetAttribute("Place", "raid")
	for name in string.gmatch(fs.readFile("src/raid/client/init.client.luau"), "Client%.(%w+)%)%.start") do
		local told = BESIDE[name]
		if name == "Curtain" then
			m.client(name).start(m.client("GunController").view)
		else
			m.client(name)
				.start(told and m.client("RaidHud")[told], name == "Outlook" and m.client("RaidHud").place or nil)
		end
	end
	return m
end

-- The same, for somebody who does everything at random there.
function clicker.fighter(
	seed: number,
	width: number,
	height: number,
	into: { world: any, me: any, models: any? }?
): any
	math.randomseed(seed)
	local self: any = setmetatable({
		random = arena.random(seed),
		missed = {},
		sheets = {},
		found = {},
		doubts = {},
		log = {},
		covered = {},
	}, clicker)
	clicker.raid(width, height, if into then into.models else nil, function(m: any)
		self.m, self.world, self.player = m, m.world, m.me
		self:watch()
	end, if into and into.world then into else nil)
	self.where = function(): string
		local gear = self.m.player.PlayerGui.Inventory.Enabled
		return if gear then "gear" elseif self.m.client("Input").inMenu() then "page" else "raid"
	end
	return self
end

return clicker
