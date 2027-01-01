--!strict
-- Somebody who presses keys and clicks at random in a raid, hurt again and again,
-- with full bags and a crate to search: nothing may stay stuck.
local clicker = require("./clicker")
local harness = require("./harness")
local roblox = require("@lune/roblox")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local V = roblox.Vector3

-- stylua: ignore
local KEYS = {
	"Tab", "F", "H", "R", "M", "O", "P", "K", "Four", "Five", "Six", "One", "Two", "Three", "V", "B", "G", "T",
	"X", "C", "Z", "Comma", "Escape", "L", "N", "J", "I", "U", "Y", "Delete", "Backspace", "Q", "E",
}
local LIMBS = { "leftLeg", "rightLeg", "leftArm", "rightArm", "stomach" }

local ids: { string } = {}
for _, def in Items.list do
	if not def.hidden and string.sub(def.id, 1, 1) ~= "@" then
		table.insert(ids, def.id)
	end
end
table.sort(ids)

local function fill(c: any, holder: any, count: number)
	for _ = 1, count do
		c.made = (c.made or 0) + 1
		local item = Inventory.new(ids[1 + math.floor(c.random() * #ids)], `own_{c.made}`)
		local stack = Items.get(item.id).stack
		if stack > 1 then
			item.count = 1 + math.floor(c.random() * stack)
		end
		Inventory.add(holder, item)
	end
end

local function start(seed: number, width: number, height: number): any
	local c = clicker.fighter(seed, width, height)
	local m, inventory = c.m, c.world.load("InventoryServer")
	c:wait(8)
	local person = inventory.person(m.me)
	for _, id in ids do
		local def = Items.get(id)
		if def.grids and table.find(def.slots, "backpack") then
			person.parts.backpack = Inventory.new(id, "pack")
			break
		end
	end
	fill(c, person, 40)
	inventory.touched(m.me)
	local crate = Inventory.new("@crate", "crate")
	fill(c, crate, 14)
	inventory.open(crate, function()
		return V.new(0, 2, -3)
	end)
	local part = m.make("Part", "Loot", m.workspace)
	part.Size, part.CFrame = V.one, roblox.CFrame.new(0, 2, -3)
	part:SetAttribute("Root", "crate")
	part:SetAttribute("Item", "@crate")
	part:AddTag("Loot")
	m.workspace.CurrentCamera.CFrame = roblox.CFrame.lookAt(V.new(0, 4.5, 0), V.new(0, 2, -3))
	c:wait(0.5)
	return c
end

local function hurt(c: any)
	local health = c.world.load("Health")
	local body = health.body(c.m.me.Character)
	if body == nil or body.dead then
		return
	end
	local part = body.parts[LIMBS[1 + math.floor(c.random() * #LIMBS)]]
	part.light = part.light or c.random() < 0.4
	part.heavy = part.heavy or c.random() < 0.2
	part.broken = part.broken or c.random() < 0.3
	part.hp = math.max(0, part.hp - c.random() * 30)
	for _, vital in { "head", "thorax" } do
		body.parts[vital].hp = body.parts[vital].max
	end
	health.setBody(c.m.me.Character, body)
	c.m.hear("HealthState", body, 20, V.new(c.random() - 0.5, 0, c.random() - 0.5))
	table.insert(c.log, "hurt")
end

local function at(c: any, control: boolean)
	local m, ctrl = c.m, roblox.Enum.KeyCode.LeftControl
	m.keys[ctrl] = control or nil
	m.move(c.random() * m.width, c.random() * m.height)
	c:step()
	local right = not control and c.random() < 0.4
	m.down(right)
	c:step()
	if c.random() < 0.5 then
		m.move(c.random() * m.width, c.random() * m.height)
		c:step()
	end
	m.up(right)
	c:step()
	m.keys[ctrl] = nil
	table.insert(c.log, if control then "ctrl" elseif right then "right" else "mouse")
end

local function act(c: any)
	local m, roll, inside = c.m, c.random(), c.where() ~= "raid"
	if roll < 0.12 then
		hurt(c)
	elseif inside and roll < 0.4 then
		local list = c:buttons()
		if #list > 0 then
			c:click(list[1 + math.floor(c.random() * #list)])
		end
	elseif inside and roll < 0.8 then
		at(c, c.random() < 0.4)
	else
		local key = if not inside and c.random() < 0.3 then "F" else KEYS[1 + math.floor(c.random() * #KEYS)]
		table.insert(c.log, `key {key}`)
		m.key(key)
		c:wait(c.random() * 0.5)
	end
	c:wait(0.1)
	if c.where() ~= "raid" then
		c:check()
	end
end

-- Lets everything go and looks whether the soldier is free again.
local function free(c: any): boolean
	local m = c.m
	for _, key in { "Escape", "Tab", "K", "P", "M" } do
		if c.where() ~= "raid" then
			m.key(key)
			c:wait(0.3)
		end
	end
	if c.where() ~= "raid" then
		c:note(`no key closes the {c.where()}`)
	end
	c:wait(10)
	if not c.world.load("Health").alive(m.me.Character) then
		return false
	end
	if m.client("GunController").handsBusy() then
		c:note("the hands stay busy")
	end
	m.key("Tab")
	c:wait(0.3)
	if not c.world.load("Health").alive(m.me.Character) then
		return false -- bled to death in just this moment: no page opens any more
	end
	if c.where() ~= "gear" then
		c:note("Tab doesn't open the gear")
	end
	m.key("Tab")
	c:wait(0.3)
	return true
end

return {
	["a friend has a mark over their head and what they call stands where it is"] = function()
		local c = start(1, 1920, 1080)
		local m = c.m
		local mate = m.make("Player", "Mara", m.player.Parent)
		mate.UserId, mate.DisplayName = 77, "Mara"
		local model = m.make("Model", "Mara", m.workspace)
		local head = m.make("Part", "Head", model)
		head.CFrame = roblox.CFrame.new(3, 4.5, -25)
		m.make("Humanoid", "Humanoid", model).Health = 100
		mate.Character = model
		local camera = m.workspace.CurrentCamera
		camera.CFrame = roblox.CFrame.lookAt(V.new(0, 4.5, 0), V.new(0, 4.5, -10))
		local state: any = { phase = "running", squad = { m.player.UserId, 77 }, exits = {}, endsAt = 2000 }
		m.hear("RaidState", state)
		m.hear("SquadCall", "enemy", 77, V.new(-6, 4, -40))
		local function words(): string
			local list = {}
			for _, label in m.player.PlayerGui.SquadCalls:GetDescendants() do
				if label.ClassName == "TextLabel" and label.Visible then
					table.insert(list, label.Text)
				end
			end
			table.sort(list)
			return table.concat(list, ", ")
		end
		c:step()
		assert(string.find(words(), "Mara, Mara: Enemy", 1, true), words())
		c:wait(7)
		assert(words() == "Mara", words())
		m.key("Tab")
		c:wait(0.3)
		assert(words() == "", "over the gear: " .. words())
	end,

	["keys and clicks at random under fire leave nothing stuck"] = function()
		local searched = false
		for seed, size in { { 1920, 1080 }, { 1096, 663 }, { 1366, 768 } } do
			local c = start(seed, size[1], size[2])
			for i = 1, 200 do
				act(c)
				searched = searched or c.m.client("InventoryClient").roots().crate ~= nil
				if i % 25 == 0 and not free(c) then
					break
				end
			end
			for what, about in c.found do
				error(`seed {seed}: {what} after {about.first}`)
			end
		end
		assert(searched, "nobody looked into the crate")
	end,
}
