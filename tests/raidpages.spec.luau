--!strict
-- Everything on the screen during a raid, played: the real client on the real
-- raid server. Where the player walks and who shoots them is made up here.
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local harness = require("./harness")
local instances = require("./instances")
local Player = require("./player")
local Server = require("./server")

local Deals = harness.shared("Traders/Deals")
local Rules = harness.shared("Raid/Rules")
local Vector2, Vector3, CFrame = roblox.Vector2, harness.Vector3, harness.CFrame

local SIZES = { { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 844, 390 }, { 2560, 1080 } }
local ZONES = { "head", "thorax", "stomach", "leftArm", "rightArm", "leftLeg", "rightLeg" }
local KEYS = {
	"Tab",
	"Escape",
	"M",
	"F",
	"Q",
	"R",
	"O",
	"H",
	"Four",
	"Five",
	"One",
	"Two",
	"Y",
	"U",
	"Comma",
	"Return",
	"Delete",
	"V",
	"L",
	"Z",
	"K",
	"J",
}
local EXIT = Vector3.new(800, 5, 0)

local function marker(world: any, tag: string, at: any, size: any): any
	local part = instances.new("Part", tag, world.workspace)
	part.CFrame, part.Position, part.Size = CFrame.new(at), at, size
	part:AddTag(tag)
	return part
end

-- A raid with a way out, chests at the start and somebody else in it.
local function start(width: number?, height: number?): (any, any, any, any)
	local world = Server.new()
	world.roll = 0
	for i = 1, 4 do
		marker(world, "PlayerSpawn", Vector3.new(i * 12, 3, 0), Vector3.one)
	end
	marker(world, "Extract", EXIT, Vector3.new(20, 14, 20)):SetAttribute("Id", "rail_tunnel")
	world.boot({ Range = { build = function() end, hit = function() end } })
	local player, other = world.join(1), world.join(2)
	local me = Player.new(world, player, width or 1920, height or 1080, true)
	me.pass(1)
	return me, world, player, other
end

local function stand(world: any, player: any, at: any)
	if player.Character then
		player.Character:PivotTo(CFrame.new(at))
		world.load("Characters").moved(player, at)
	end
end

local function shoot(world: any, player: any, by: any, damage: number, zone: string?)
	local shot = { damage = damage, penetration = 90, armorDamage = 1, by = by.Character }
	world.load("Health").damage(player.Character, zone or "thorax", shot)
end

-- Next, next, until the raid is behind them: without a lobby they start again.
local function through(me: any, player: any): { string }
	local pages = {}
	while player.Character == nil or player.Character:FindFirstChildOfClass("Humanoid").Health <= 0 do
		me.pass(4)
		table.insert(pages, (string.sub(me.words(), 1, 900)))
		assert(#pages < 12 + Rules.RESULT, table.concat(pages, "\n"))
		me.key("F")
	end
	return pages
end

return {
	["in the first raids a key shows up when it's needed, once"] = function()
		local me, world, player, other = start()
		assert(string.find(me.words(), "Treat your wounds") == nil, me.words())
		shoot(world, player, other, 40, "leftArm")
		me.pass(1)
		assert(string.find(me.words(), "Treat your wounds"), me.words())
		me.pass(25)
		assert(string.find(me.words(), "Treat your wounds") == nil, "it nags")
		assert(string.find(me.words(), "Time and ways out"), me.words())
		me.key("O")
		me.pass(12)
		assert(string.find(me.words(), "Time and ways out") == nil, "they know it by now")
		-- Who has been here often needs none of it.
		local me2, world2, player2, other2 = start()
		me2.load("ProgressClient").get().record.raids = 3
		shoot(world2, player2, other2, 40, "leftArm")
		me2.pass(1)
		assert(string.find(me2.words(), "Treat your wounds") == nil, me2.words())
	end,
	["getting out: every page of it, and home"] = function()
		local me, world, player = start()
		stand(world, player, EXIT)
		me.pass(12)
		assert(world.last(player, "RaidResult")[1].outcome == "extracted")
		local pages = through(me, player)
		-- They killed nobody and found nothing: no page about that.
		assert(#pages == 3, table.concat(pages, "\n"))
		assert(string.find(pages[1], "RUN THROUGH") and string.find(pages[2], "+180", 1, true))
	end,
	["dying: what happened, what is lost, and home"] = function()
		local me, world, player, other = start()
		shoot(world, player, other, 500, "head")
		me.pass(6)
		assert(string.find(me.words(), "YOU DIED"), me.words())
		local pages = through(me, player)
		assert(#pages >= 3 and string.find(pages[3], "ONLY FREE GEAR"), table.concat(pages, "\n"))
		-- The next raid starts with nothing of this one on the screen.
		me.pass(1)
		assert(not string.find(me.words(), "NEXT"), me.words())
	end,
	["no page opens over the result, and NEXT can be clicked"] = function()
		local me, world, player, other = start()
		shoot(world, player, other, 500, "head")
		me.pass(6)
		for _, key in { "Tab", "O", "M" } do
			me.key(key)
			assert(not me.load("Input").inMenu(), `{key} opened something`)
		end
		assert(me.press("next"), me.words())
		assert(string.find(me.words(), "KILLED"), me.words())
		assert(me.press("next") and me.press("back"), me.words())
		assert(string.find(me.words(), "KILLED"), me.words())
		assert(me.press("next") and string.find(me.words(), "ONLY FREE GEAR"), me.words())
		me.pass(3)
		assert(me.press("next"))
		me.pass(3)
		assert(player.Character and me.input.MouseIconEnabled == false, me.words())
		me.key("Tab")
		assert(me.load("Input").inMenu(), "the bag opens in the next raid")
	end,
	["an open bag covers the first words, and the health tab treats"] = function()
		local me, world, player, other = start()
		shoot(world, player, other, 60)
		me.pass(1)
		assert(string.find(me.words(), "LOWER TOWN"), me.words())
		me.key("Tab")
		me.pass(0.5)
		assert(not string.find(me.words(), "LOWER TOWN"), me.words())
		assert(me.press("tab", "Health"), me.words())
		me.pass(0.5)
		assert(me.press("treatZone", "thorax"), me.words())
		me.pass(12)
		assert(not string.find(me.words(), "Heavy bleeding"), me.words())
	end,
	["whatever happens in a raid, nothing breaks"] = function()
		math.randomseed(tonumber(process.env.SEED) or 3)
		local clicks = tonumber(process.env.CLICKS) or 250
		local size = SIZES[math.random(1, #SIZES)]
		local me, world, player, other = start(size[1], size[2])
		if math.random() < 0.7 then
			world.workspace:SetAttribute("Chart", "station_street")
		end
		local function anywhere(): any
			return Vector2.new(math.random(0, size[1] - 1), math.random(0, size[2] - 1))
		end
		local function button(): any
			local all = me.buttons()
			return if #all > 0 then all[math.random(1, #all)] else nil
		end
		local seen: { [string]: number } = {}
		local stuck = 0
		local happens: { [string]: () -> () } = {
			hurt = function()
				shoot(world, player, other, math.random(5, 60), ZONES[math.random(1, #ZONES)])
			end,
			killed = function()
				shoot(world, player, other, 500, "head")
			end,
			-- A body to search, right next to them.
			corpse = function()
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if root and other.Character then
					stand(world, other, root.Position + Vector3.new(0, 0, -3))
					shoot(world, other, player, 500, "head")
				end
			end,
			out = function()
				stand(world, player, EXIT)
			end,
			back = function()
				stand(world, player, Vector3.new(12, 3, 0))
			end,
			late = function()
				world.now += math.random(1, 600)
			end,
		}
		local rare = { "killed", "out", "corpse", "late", "back", "hurt", "hurt", "hurt" }
		for i = 1, clicks do
			local did, dice = "", math.random()
			local ok, problem = pcall(function()
				if dice < 0.35 then
					local one = button()
					did = if one then `{one.action.name} {one.action.arg}` else "nothing there"
					if one then
						seen[one.action.name] = (seen[one.action.name] or 0) + 1
						me.click(one.at, math.random() < 0.2)
					end
				elseif dice < 0.5 then
					local from, to = button(), button()
					did = "a drag"
					me.input.down = if math.random() < 0.2 then { LeftShift = true } else {}
					me.drag(
						if from then from.at else anywhere(),
						if to and math.random() < 0.7 then to.at else anywhere(),
						if math.random() < 0.2 then "R" else nil
					)
					me.input.down = {}
				elseif dice < 0.55 then
					did = "the wheel"
					me.wheel(anywhere(), math.random(-3, 3))
				elseif dice < 0.65 then
					did = "somewhere"
					me.click(anywhere(), math.random() < 0.5)
				elseif dice < 0.93 then
					local key = KEYS[math.random(1, #KEYS)]
					did = `[{key}]`
					me.key(key)
				else
					did = rare[math.random(1, #rare)]
					seen[did] = (seen[did] or 0) + 1
					happens[did]()
				end
				me.pass(if math.random() < 0.1 then 4 else math.random() * 0.3)
			end)
			if process.env.TALK then
				print(i, did)
			end
			assert(ok, `after {i}, {did}: {problem}`)
			-- A dead player with nothing to press would be stuck there.
			local alive = player.Character and player.Character:FindFirstChildOfClass("Humanoid").Health > 0
			stuck = if alive then 0 else stuck + 1
			if stuck > 60 then
				through(me, player)
				stuck = 0
			end
		end
		if process.env.TALK then
			print(seen)
		end
	end,
}
