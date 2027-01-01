--!strict
-- The lobby as somebody really finds it: the real client on the real server code is
-- played, and every page drawn without Studio. lune run tools/preview/live <folder>
-- [width] [height] [folder with icons] [actions: "go stash", "step ready" ...]. Each
-- action is pressed in turn and then drawn.
local fs = require("@lune/fs")
local process = require("@lune/process")
local draw = require("./sheet")
local harness = require("../../tests/harness")
local Player = require("../../tests/player")
local Server = require("../../tests/server")

local folder = process.args[1]
local width, height = tonumber(process.args[2]) or 1920, tonumber(process.args[3]) or 1080
local icons = process.args[4]

local world = Server.new()
world.boot({}, "hideout")
local player = world.join(1)
world.pass(0.5)
local me = Player.new(world, player, width, height)
local Looks = harness.shared("Wear/Looks")
world.ask(player, "Soldier", "Karl Brandt", Looks.write(Looks.DEFAULT))
world.pass(0.5)
me.pass(0.5)

local function save(name: string)
	local all: { any } = {}
	for _, view in me.visible() do
		for _, element in view.sheet do
			local copy = table.clone(element)
			copy.x += view.at.X
			copy.y += view.at.Y
			table.insert(all, copy)
		end
	end
	fs.writeFile(`{folder}/{name}.html`, draw(all, width, height, "#1c1d1b", icons))
end

local actions = {}
for i = 5, #process.args do
	table.insert(actions, process.args[i])
end
save("0-start")
-- "?" in place of an action prints what could be pressed.
for i, action in actions do
	local name, arg = string.match(action, "^(%S+)%s*(.*)$")
	local found = name == "?"
	if found then
		for _, button in me.buttons() do
			print("   ", button.action.name, button.action.arg, button.text)
		end
		continue
	end
	for _, button in me.buttons() do
		if button.action.name == name and (arg == "" or tostring(button.action.arg) == arg) then
			me.click(button.at)
			found = true
			break
		end
	end
	me.pass(1)
	local file = string.gsub(action, "[^%w]+", "-")
	print(i, action, if found then "" else "NOT THERE")
	save(`{i}-{file}`)
end
if me.said and #me.said > 0 then
	print(me.said)
end
