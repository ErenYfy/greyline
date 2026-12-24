--!strict
-- The list of uniforms in the lobby. Kept plain: it gets its look together with
-- the other screens.
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Uniforms = require("./Uniforms")

local UniformLayout = {}

local ROW, GAP, HEAD = 36, 4, 64

local function rgb(hex: string): Style.Colour
	local n = tonumber(hex, 16) :: number
	return { n // 65536, n // 256 % 256, n % 256 }
end

function UniformLayout.solve(picked: string, width: number, height: number): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	Sheet.box(sheet, 0, 0, width, height, Style.back, Style.backFade)
	local w = math.min(420, width - 40)
	local h = HEAD + #Uniforms.list * (ROW + GAP) + 16
	local x, y = (width - w) // 2, math.max(0, (height - h) // 2)
	Sheet.box(sheet, x, y, w, h, Style.panel)
	Sheet.text(sheet, x + 20, y + 20, 200, "UNIFORM", { size = 18, bold = true })
	Sheet.button(sheet, x + w - 96, y + 16, 80, 30, "Close", { name = "close", arg = nil }, { size = 13 })
	for i, uniform in Uniforms.list do
		local top = y + HEAD + (i - 1) * (ROW + GAP)
		local mine = uniform.id == picked
		Sheet.box(sheet, x + 16, top, w - 32, ROW, Style.cell)
		if mine then
			Sheet.box(sheet, x + 16, top, 3, ROW, Style.accent)
		end
		local jacket, trousers = Uniforms.colours(uniform.id)
		Sheet.box(sheet, x + 28, top + 7, 14, ROW - 14, rgb(jacket))
		Sheet.box(sheet, x + 42, top + 7, 14, ROW - 14, rgb(trousers))
		Sheet.text(sheet, x + 70, top + 8, w - 190, uniform.name, { size = 15 })
		if mine then
			Sheet.text(
				sheet,
				x + w - 116,
				top + 9,
				88,
				"Wearing",
				{ size = 13, colour = Style.accent, align = "right" }
			)
		else
			Sheet.button(
				sheet,
				x + w - 92,
				top + 4,
				72,
				ROW - 8,
				"Wear",
				{ name = "pick", arg = uniform.id },
				{ size = 13 }
			)
		end
	end
	return sheet
end

return UniformLayout
