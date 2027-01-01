--!strict
-- A raid as somebody sees it: the real client on the real server code, drawn without
-- Studio. lune run tools/preview/live_raid <folder> [width] [height] [folder with
-- icons] [what to do: "wait 5", "key P", "click quit", "die", "stand rail_tunnel"].
-- Each is done in turn and then drawn.
local fs = require("@lune/fs")
local process = require("@lune/process")
local clicker = require("../../tests/clicker")
local draw = require("./sheet")

local folder = process.args[1]
local width, height = tonumber(process.args[2]) or 1920, tonumber(process.args[3]) or 1080
local icons = process.args[4]
local GAME = "url(game.jpg) center/cover, linear-gradient(#8d99a0,#6d7466 55%,#4c4f3f)"

local c = clicker.fighter(1, width, height)
c:wait(9)

local function save(name: string)
	local all: { any }, front = {}, c:front()
	for i = #front, 1, -1 do
		for _, element in front[i].sheet do
			local copy = table.clone(element)
			copy.x += front[i].x
			copy.y += front[i].y
			table.insert(all, copy)
		end
	end
	fs.writeFile(`{folder}/{name}.html`, draw(all, width, height, GAME, icons))
end

save("0-start")
for i = 5, #process.args do
	local what = process.args[i]
	local name, arg = string.match(what, "^(%S+)%s*(.*)$")
	if name == "wait" then
		c:wait(tonumber(arg) or 1)
	elseif name == "key" then
		c.m.key(arg)
		c:wait(0.5)
	elseif name == "die" then
		c.player.Character:FindFirstChildOfClass("Humanoid").Health = 0
		c:wait(0.5)
	elseif name == "?" then
		print(c:state())
	elseif name == "click" then
		local found = false
		for _, button in c:buttons() do
			if button.action.name == arg and not found then
				found = true
				c:click(button)
			end
		end
		print(what, if found then "" else "NOT THERE")
		c:wait(0.5)
	end
	save(`{i - 4}-{(string.gsub(what, "[^%w]+", "-"))}`)
end
