--!strict
-- The few colours and letters that Menu/Look doesn't set: the compass, the
-- finger's cursor, and what a sheet falls back to. Every screen uses Menu/Look.
-- Plain numbers (0 to 255), so the offline previews use exactly the game's own.
export type Colour = { number }

local Style = {}

Style.back = { 12, 11, 9 } :: Colour
Style.text = { 226, 220, 204 } :: Colour
Style.accent = { 201, 165, 92 } :: Colour
Style.accentHigh = { 226, 197, 131 } :: Colour

-- Titillium Web comes with Roblox. Its letters are small for their size, so
-- sheets give sizes as if it were a common font and SheetView makes up for it.
Style.font = "rbxasset://fonts/families/TitilliumWeb.json"
Style.fontScale = 1.27

function Style.mix(a: Colour, b: Colour, share: number): Colour
	local out = {}
	for i = 1, 3 do
		out[i] = math.floor(a[i] + (b[i] - a[i]) * share + 0.5)
	end
	return out
end

return Style
