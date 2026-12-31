--!strict
-- The loading screen: its colours are the menus', and it fits every screen.
local harness = require("./harness")
local Layout = require("../src/first/Layout")
local Look = harness.shared("Menu/Look")

local SIZES = { { 1920, 1080 }, { 3840, 2160 }, { 1280, 720 }, { 844, 390 }, { 1024, 768 } }

local function solve(width: number, height: number, share: number, tip: number): { any }
	return Layout.solve({
		width = width,
		height = height,
		place = "raid",
		step = "Unpacking",
		share = share,
		tip = tip,
		skip = true,
		passed = 75,
	})
end

return {
	["it has the colours and letters of the menus"] = function()
		for name, colour in Layout.COLOURS do
			for i = 1, 3 do
				assert(colour[i] == Look[name][i], name)
			end
		end
		assert(Layout.FONT == Look.font)
	end,
	["it calls the places what the game calls them"] = function()
		local Grounds = harness.shared("Raid/Grounds")
		local now = Grounds.get(Grounds.NOW)
		assert(Layout.PLACES.raid[1] == string.upper(now.name))
		assert(Layout.PLACES.raid[2] == Grounds.TOWN)
	end,
	["everything is on the screen, and no tip is too long for its line"] = function()
		for _, size in SIZES do
			for tip = 1, #Layout.TIPS do
				for _, e in solve(size[1], size[2], 0.5, tip) do
					local name = `{e.text or "box"} at {size[1]} x {size[2]}`
					assert(e.x >= 0 and e.y >= 0 and e.y + e.h <= size[2], name)
					assert(e.x + e.w <= size[1], name)
					if e.text then
						-- Letters are at most half as wide as they are high.
						local wide = #e.text * e.size * 0.55
						assert(wide <= e.w, `{name}: {wide} of {e.w}`)
					end
				end
			end
		end
	end,
	["the bar shows what is done"] = function()
		local function bar(share: number): (number, string)
			local sheet = solve(1920, 1080, share, 1)
			local words = ""
			for _, e in sheet do
				words = if e.text and string.find(e.text, "%%") then e.text else words
			end
			return sheet[#sheet].w, words
		end
		local none, zero = bar(0)
		local half, fifty = bar(0.5)
		local whole, hundred = bar(1)
		assert(none == 0 and half * 2 == whole and whole == 1920)
		assert(zero == "0 %" and fifty == "50 %" and hundred == "100 %")
	end,
}
