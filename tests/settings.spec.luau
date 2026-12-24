--!strict
-- Settings, keys, the compass and the introduction.
local harness = require("./harness")
local Server = require("./server")
local Compass = harness.shared("Raid/Compass")
local Intro = harness.shared("Intro")
local Keys = harness.shared("Keys")
local Settings = harness.shared("Settings")
local SettingsLayout = harness.shared("Menu/SettingsLayout")
local Sheet = harness.shared("Menu/Sheet")
local Vector3 = harness.Vector3

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-6
end

-- Every action on a key of its own.
local function sound(custom: any)
	local on = {}
	for _, action in Keys.ACTIONS do
		local key = Keys.of(custom, action.id)
		assert(Keys.can(key) and on[key] == nil, `{action.id} and {on[key]} on {key}`)
		on[key] = action.id
	end
end

return {
	["a new key takes the place of the old one and nothing is left without"] = function()
		sound({})
		local custom = Keys.set({}, "interact", "R")
		assert(Keys.of(custom, "interact") == "R" and Keys.of(custom, "reload") == "F")
		sound(custom)
		custom = Keys.set(custom, "interact", "F")
		assert(next(custom) == nil, "back to normal is no change at all")
		for _, key in { "W", "Space", "Escape", "Slash", "Four", "nonsense" } do
			assert(Keys.set({}, "interact", key) == nil, key)
		end
		assert(Keys.set({}, "dance", "F") == nil)
	end,
	["however often keys are changed, each action keeps one of its own"] = function()
		math.randomseed(4)
		local names = { "MouseButton1", "MouseButton3", "LeftControl", "Tab", "M", "Comma", "I" }
		for _, action in Keys.ACTIONS do
			table.insert(names, action.keys[1])
		end
		local custom = {}
		for _ = 1, 3000 do
			local action = Keys.ACTIONS[math.random(1, #Keys.ACTIONS)].id
			custom = Keys.set(custom, action, names[math.random(1, #names)])
			sound(custom)
			local again = Keys.clean(custom)
			for id, key in custom do
				assert(again[id] == key, "a good set isn't changed by checking it")
			end
		end
	end,
	["a second key gives way"] = function()
		assert(Keys.all({}).LeftControl == "crouch" and Keys.all({}).C == "crouch")
		local custom = Keys.set({}, "melee", "LeftControl")
		assert(Keys.all(custom).LeftControl == "melee" and Keys.all(custom).C == "crouch")
	end,
	["lines on screen name the player's own key"] = function()
		assert(Keys.show({}, "[F]  Open") == "[F]  Open")
		local custom = { interact = "I", sprint = "CapsLock" }
		assert(Keys.show(custom, "[F]  Open [the] 100%") == "[I]  Open [the] 100%")
		assert(Keys.show(custom, "hold [Shift]") == "hold [Caps Lock]")
	end,
	["whatever is sent, only sensible settings are kept"] = function()
		local usual = Settings.clean(nil)
		assert(usual.mouse == 1 and usual.all == 1 and usual.cards == false and usual.hints == 0)
		for _, bad in { 5, "x", { mouse = 0 / 0, all = -4, world = "loud", hints = 1e9 } } :: { any } do
			local new = Settings.clean(bad)
			assert(new.mouse == 1 and new.all >= 0 and new.world == 1 and new.hints <= 100)
		end
		local new =
			Settings.clean({ mouse = 99, aim = 0.34, keys = { fire = "W", aim = "R", reload = 7 }, x = 1 })
		assert(new.mouse == 3 and near(new.aim, 0.3) and next(new.keys) == nil and (new :: any).x == nil)
		assert(next(Settings.clean({ keys = { "a", fire = {} } }).keys) == nil)
	end,
	["mouse speed counts everywhere, the aiming one only with the gun up"] = function()
		local s = Settings.clean({ mouse = 2, aim = 0.5 })
		assert(near(Settings.look(s, 1, 0), 2) and near(Settings.look(s, 0.6, 1), 0.6))
	end,
	["every value on the settings page can be clicked, on small screens too"] = function()
		for _, size in { { 1280, 720 }, { 1920, 1080 }, { 2560, 1080 } } do
			local sheet = SettingsLayout.solve({
				width = size[1],
				height = size[2],
				settings = Settings.clean(nil),
			})
			local seen: { [string]: number } = {}
			for _, e in sheet do
				if e.action then
					local action = Sheet.at(sheet, e.x + e.w / 2, e.y + e.h / 2)
					assert(action == e.action, `{e.action.name} is covered at {size[1]}`)
					assert(e.x + e.w <= size[1] and e.y + e.h <= size[2], `{e.text} is outside at {size[1]}`)
					local arg: any = e.action.arg
					local id = if e.action.name == "set" then arg.id else e.action.name
					seen[id] = (seen[id] or 0) + 1
					if e.action.name == "set" then
						local new: any = Settings.clean({ [arg.id] = arg.value })
						assert(near(new[arg.id], arg.value), `{arg.id} {arg.value}`)
					end
				end
			end
			assert(seen.mouse == 30 and seen.all == 21 and seen.key == #Keys.ACTIONS and seen.go == 11)
		end
	end,
	["settings are saved and come back in the next raid"] = function()
		local together = Server.shared()
		local function visit(): (any, any)
			local world = Server.new(together)
			for _, name in { "Preferences", "Saves" } do
				world.load(name).start()
			end
			local player = world.join(1, Vector3.new(0, 3, 0))
			world.pass(0.3)
			return world, player
		end
		local world, player = visit()
		assert(world.last(player, "Settings")[1].mouse == 1)
		world.ask(
			player,
			"Settings",
			{ mouse = 0.5, keys = { interact = "CapsLock" }, cards = true, hints = 3 }
		)
		world.quit(player)
		world.pass(1)
		world, player = visit()
		local got = world.last(player, "Settings")[1]
		assert(got.mouse == 0.5 and got.keys.interact == "CapsLock" and got.cards and got.hints == 3)
	end,
	["the compass points north along -Z and turns the right way"] = function()
		assert(
			near(Compass.bearing(Vector3.new(0, 0, -1)), 0)
				and near(Compass.bearing(Vector3.new(1, 0, 0)), 90)
		)
		assert(near(Compass.off(350, 10), 20) and near(Compass.off(10, 350), -20))
		local function x(look: number, word: string): number?
			for _, e in Compass.solve({ width = 1920, look = look, squad = {} }) do
				if e.text == word then
					return e.x + e.w / 2
				end
			end
			return nil
		end
		assert(near(x(0, "N") :: number, 960) and x(0, "S") == nil)
		assert((x(20, "N") :: number) < 960 and (x(340, "N") :: number) > 960, "turning right moves it left")
		for look = 0, 359, 7 do
			for _, e in Compass.solve({ width = 1920, look = look, squad = { 0, 180, 270 } }) do
				assert(e.x > 700 and e.x + e.w < 1220)
			end
		end
	end,
	["hints go one by one, away when done or after a while, and never again"] = function()
		local state = Intro.new(0)
		local text, over = Intro.step(state, 0.1, {})
		assert(text == nil and not over)
		Intro.step(state, 10, {})
		assert(Intro.step(state, 0.1, {}) == Intro.HINTS[1].text)
		text, over = Intro.step(state, 0.1, { [Intro.HINTS[1].by[1]] = true })
		assert(text == nil and over and state.at == 2)
		local count = 1
		for _ = 1, 10000 do
			local _, done = Intro.step(state, 0.1, {})
			count += if done then 1 else 0
		end
		assert(count == #Intro.HINTS and Intro.step(Intro.new(count), 100, {}) == nil)
		-- Every key named in a hint is a real one, and so is every action.
		local custom = {}
		for _, action in Keys.ACTIONS do
			custom[action.id] = "Comma"
		end
		for _, hint in Intro.HINTS do
			for _, action in hint.by do
				assert(custom[action], action)
			end
			assert(
				not string.find(string.gsub(Keys.show(custom, hint.text), "%[,%]", ""), "[", 1, true),
				hint.text
			)
		end
	end,
}
