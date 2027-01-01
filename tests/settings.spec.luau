--!strict
-- Settings, keys, the compass and the introduction.
local harness = require("./harness")
local Server = require("./server")
local Compass = harness.shared("Raid/Compass")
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
		for _, key in
			{ "W", "Space", "Escape", "Slash", "BackSlash", "Four", "Up", "Left", "Delete", "nonsense" }
		do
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
			custom = Keys.set(custom, action, names[math.random(1, #names)]) or custom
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
	["keys are called what is printed on them"] = function()
		local function keyboard(own: { [string]: string })
			Keys.read(function(key)
				return own[key] or if #key == 1 then string.lower(key) else ""
			end)
		end
		keyboard({ Y = "z", Z = "y", Semicolon = "ö", Minus = "ß", Comma = "," }) -- German
		assert(Keys.name("Z") == "Y" and Keys.name("Y") == "Z" and Keys.name("Semicolon") == "Ö")
		assert(Keys.name("Tab") == "Tab" and Keys.name("One") == "1" and Keys.name("Minus") == "ß")
		assert(Keys.show({ interact = "Y" }, "[F]  Open") == "[Z]  Open")
		assert(Keys.show({}, "[Z]  Lie down") == "[Y]  Lie down", "also with no key changed")
		keyboard({ I = "ı", Quote = "i", Comma = "ö", LeftBracket = "ğ" }) -- Turkish
		assert(Keys.name("I") == "I" and Keys.name("Quote") == "İ")
		assert(Keys.name("Comma") == "Ö" and Keys.name("LeftBracket") == "Ğ")
		keyboard({ W = "z", A = "q", Q = "a", Z = "w" }) -- French
		assert(Keys.show({}, "[#W #A #S #D]") == "[Z Q S D]" and Keys.plain("#R") == "R")
		assert(Keys.plain("Ctrl + click") == "Ctrl + click")
		Keys.read(function()
			return ""
		end)
		assert(Keys.name("Z") == "Z")
	end,
	["the settings say what moved, and Ctrl as long as it crouches"] = function()
		local custom, moved = Keys.set({}, "interact", "R")
		assert(moved == "Reload" and select(2, Keys.set({}, "interact", "CapsLock")) == nil)
		assert(Keys.names(custom, "reload") == "F" and Keys.names({}, "crouch") == "C, Ctrl")
		assert(Keys.names(assert(Keys.set({}, "melee", "LeftControl")), "crouch") == "C")
		assert(Keys.names(assert(Keys.set({}, "crouch", "LeftControl")), "crouch") == "Ctrl")
	end,
	["a controller has a button for everything, and never two things on one"] = function()
		local Pad = harness.shared("Pad")
		for _, action in Keys.ACTIONS do
			assert(Pad.label(action.id) or action.id == "aside", action.id)
		end
		local on = {}
		for _, bind in Pad.BINDS do
			local key = `{bind.when} {bind.button} {bind.hold}`
			assert(on[key] == nil, `{bind.action} and {on[key]}`)
			on[key] = bind.action
		end
		assert(Pad.pick("DPadUp", { LB = true, aim = true }) == "lamps" and Pad.pick("DPadUp", {}) == "heal")
		assert(Pad.pick("ButtonR2", { aim = true }) == "fire" and Pad.pick("ButtonA", {}) == nil)
		assert(Pad.label("raid") == "LB + Y" and Pad.label("prone") == "Hold B")
		assert(Pad.label("leanLeft") == "LT + Pad left" and Pad.label("leanLeft", true) == "B")
		Pad.sony(true)
		assert(Pad.label("raid") == "L1 + Triangle" and Pad.plain("{ButtonA} twice") == "Cross twice")
		Pad.sony(false)
		-- Gently near the middle, nothing from a worn stick.
		local side, up = Pad.look(0.1, 0.05, 0, 1, 1)
		assert(side == 0 and up == 0)
		local little, all = Pad.look(0.4, 0, 0, 1, 1), Pad.look(1, 0, 0, 1, 1)
		assert(little < 0 and all / little > 4, "no fine aim")
	end,
	["lines on screen name the player's own key"] = function()
		assert(Keys.show({}, "[F]  Open") == "[F]  Open")
		local custom = { interact = "I", sprint = "CapsLock" }
		assert(Keys.show(custom, "[F]  Open [the] 100%") == "[I]  Open [the] 100%")
		assert(Keys.show(custom, "hold [Shift]") == "hold [Caps Lock]")
	end,
	["whatever is sent, only sensible settings are kept"] = function()
		local usual = Settings.clean(nil)
		assert(usual.mouse == 1 and usual.all == 1 and usual.cards == false)
		for _, bad in { 5, "x", { mouse = 0 / 0, all = -4, world = "loud" } } :: { any } do
			local new = Settings.clean(bad)
			assert(new.mouse == 1 and new.all >= 0 and new.world == 1)
		end
		local new =
			Settings.clean({ mouse = 99, aim = 0.34, keys = { fire = "W", aim = "R", reload = 7 }, x = 1 })
		assert(new.mouse == 3 and near(new.aim, 0.3) and next(new.keys) == nil and (new :: any).x == nil)
		assert(Settings.clean({ detail = 2, effects = 7, shadows = 1.5 }).detail == 2)
		assert(
			Settings.clean({ effects = 7 }).effects == 0 and Settings.clean({ shadows = 1.5 }).shadows == 0
		)
		assert(next(Settings.clean({ keys = { "a", fire = {} } }).keys) == nil)
	end,
	["mouse speed counts everywhere, the aiming one only with the gun up"] = function()
		local s = Settings.clean({ mouse = 2, aim = 0.5 })
		assert(near(Settings.look(s, 1, 0), 2) and near(Settings.look(s, 0.6, 1), 0.6))
		-- A speed of its own for irons and dots, scopes, and strong ones.
		s = Settings.clean({ aim = 0.5, scope = 0.7, far = 0.3 })
		for times, speed in { [1] = 0.5, [1.5] = 0.5, [2] = 0.7, [4] = 0.7, [6] = 0.3, [25] = 0.3 } do
			assert(near(Settings.look(s, 1, 1, times), speed), times)
			assert(near(Settings.look(s, 1, 0, times), 1), "only with the gun up")
		end
	end,
	["every value on the settings page can be clicked, on small screens too"] = function()
		for _, size in { { 1280, 720 }, { 1920, 1080 }, { 2560, 1080 } } do
			local seen: { [string]: number } = {}
			local all: { { sheet: any, e: any } } = {}
			for _, tab in SettingsLayout.TABS do
				local sheet = SettingsLayout.solve({
					width = size[1],
					height = size[2],
					settings = Settings.clean(nil),
					tab = tab.id,
				})
				for _, e in sheet do
					table.insert(all, { sheet = sheet, e = e })
				end
			end
			for _, each in all do
				local sheet, e = each.sheet, each.e
				if e.action then
					local action = Sheet.at(sheet, e.x + e.w / 2, e.y + e.h / 2)
					assert(action == e.action, `{e.action.name} is covered at {size[1]}`)
					assert(e.x + e.w <= size[1] and e.y + e.h <= size[2], `{e.text} is outside at {size[1]}`)
					local arg: any = e.action.arg
					local id = if e.action.name == "set" then arg.id else e.action.name
					seen[id] = (seen[id] or 0) + 1
					if e.action.name == "set" then
						local new: any = Settings.clean({ [arg.id] = arg.value })
						assert(
							new[arg.id] == arg.value
								or type(arg.value) == "number" and near(new[arg.id], arg.value),
							`{arg.id} {arg.value}`
						)
					end
				end
			end
			assert(seen.mouse == 30 and seen.all == 21 and seen.key == #Keys.ACTIONS and seen.go == 36)
			assert(seen.detail == 4 and seen.shadows == 4 and seen.grass == nil and seen.speedShown == 2)
		end
	end,
	["a bar can be dragged, past its ends too"] = function()
		local sheet = SettingsLayout.solve({
			width = 1920,
			height = 1080,
			settings = Settings.clean(nil),
			tab = "graphics",
		})
		assert(SettingsLayout.slide(sheet, "fov", 0) == 60 and SettingsLayout.slide(sheet, "fov", 1900) == 90)
		for _, e in sheet do
			if e.action and e.action.name == "set" and type(e.action.arg.value) == "number" then
				local arg = e.action.arg
				assert(SettingsLayout.slide(sheet, arg.id, e.x + e.w / 2) == arg.value)
			end
		end
		assert(SettingsLayout.slide(sheet, "aimless", 500) == nil)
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
		world.ask(player, "Settings", { mouse = 0.5, keys = { interact = "CapsLock" }, cards = true })
		world.quit(player)
		world.pass(1)
		world, player = visit()
		local got = world.last(player, "Settings")[1]
		assert(got.mouse == 0.5 and got.keys.interact == "CapsLock" and got.cards)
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
	["what opens a menu can't be put on a click, not even in a swap"] = function()
		for _, id in { "inventory", "map", "settings" } do
			assert(Keys.set({}, id, "MouseButton1") == nil and Keys.set({}, id, "MouseButton2") == nil, id)
			assert(Keys.set({}, "fire", Keys.of({}, id)) == nil, "it would get the click")
			assert(Keys.of(Keys.clean({ [id] = "MouseButton1", fire = "G" }), id) ~= "MouseButton1")
		end
		assert(Keys.of(Keys.set({}, "map", "MouseButton3"), "map") == "MouseButton3")
		sound(Keys.clean({ inventory = "MouseButton1", fire = "Tab" }))
	end,
}
