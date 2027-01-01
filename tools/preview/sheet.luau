--!strict
-- Draws a sheet (Shared/Menu/Sheet) as a web page, the way client/SheetView does
-- in the game. Used by the other previews.
--
-- The game's font comes with Roblox; for the pictures put the npm package
-- @fontsource/titillium-web next to the pages, unpacked as "fonts", and
-- @fontsource/roboto-condensed as "fonts-look". Item pictures are taken from
-- `icons`, a folder with <item id>.png.
local fs = require("@lune/fs")

local built = require("./built")
local harness = require("../../tests/harness")
local Style = harness.shared("Menu/Style")

local ALIGN = { left = "flex-start", right = "flex-end", middle = "center" }
local DOWN = { top = "flex-start", middle = "center", bottom = "flex-end" }
local CORNERS: { [string]: string } = {
	upleft = "100% 100%",
	upright = "0% 100%",
	downleft = "100% 0%",
	downright = "0% 0%",
}
-- How thin the picture of a glow is from its middle to its edge.
local GLOW = { { 0, 0 }, { 0.1, 0.1 }, { 0.35, 0.67 }, { 0.5, 0.86 }, { 0.7, 0.96 }, { 1, 1 } }
local THINNER = { left = "to left", right = "to right", up = "to top", down = "to bottom" }
local CSS = [[
@font-face{font-family:L;font-weight:400;src:url(fonts-look/files/roboto-condensed-latin-400-normal.woff2)}
@font-face{font-family:L;font-weight:700;src:url(fonts-look/files/roboto-condensed-latin-700-normal.woff2)}
@font-face{font-family:T;font-weight:400;src:url(fonts/files/titillium-web-latin-400-normal.woff2)}
@font-face{font-family:T;font-weight:700;src:url(fonts/files/titillium-web-latin-700-normal.woff2)}
body{margin:0;overflow:hidden;font-family:T}
i,p,img{position:absolute;margin:0;box-sizing:border-box}
p{display:flex;white-space:nowrap;overflow:hidden;line-height:1.2;text-shadow:0 1px 2px #000a}
p.flat{text-shadow:none}
]]

local function css(c: any, fade: number?): string
	return `rgba({c[1]},{c[2]},{c[3]},{1 - (fade or 0)})`
end

local function ramp(e: any): string
	local stops = {}
	for _, at in GLOW do
		table.insert(stops, `{css(e.fill, 1 - (1 - (e.fade or 0)) * (1 - at[2]))} {at[1] * 100}%`)
	end
	return table.concat(stops, ",")
end

local function escape(text: string): string
	return (string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"))
end

local function picture(e: any, icons: string?): string
	local name = if e.gun and icons then built(e.gun, icons) or e.picture else e.picture
	if name == nil or icons == nil or not fs.isFile(`{icons}/{name}.png`) then
		return ""
	end
	if e.piece then
		local p = e.piece
		local w, h = e.w / p.w, e.h / p.h
		return `<i style="position:absolute;inset:0;background:url(file://{icons}/{name}.png) {-p.x * w}px {-p.y * h}px/{w}px {h}px no-repeat"></i>`
	end
	local share = 1 - (e.pad or 0)
	local w, h = e.w * share, e.h * share
	if e.turned then
		w, h = h, w
	end
	local turn = if e.turned then "transform:rotate(-90deg);" else ""
	if e.shape then
		turn ..= "filter:brightness(0);"
	end
	return `<img src="file://{icons}/{name}.png" style="object-fit:contain;width:{w}px;height:{h}px;left:{(e.w - w) / 2}px;top:{(e.h - h) / 2}px;opacity:{1 - (e.fade or 0)};{turn}">`
end

-- `back` is the css background behind it all.
return function(sheet: { any }, width: number, height: number, back: string, icons: string?): string
	local out = {}
	for _, e in sheet do
		local place = `left:{e.x}px;top:{e.y}px;width:{e.w}px;height:{e.h}px;`
		if e.turn then
			place ..= `transform:rotate({e.turn}deg);`
		end
		if e.cut then
			place ..= `clip-path:inset({math.max(0, e.cut[1] - e.y)}px 0 {math.max(0, e.y + e.h - e.cut[2])}px);`
		end
		local box = ""
		if e.fill then
			box ..= if e.soft and CORNERS[e.fades]
				then `background:radial-gradient({e.w}px {e.h}px at {CORNERS[e.fades]},{ramp(e)});`
				elseif e.soft and e.fades then `background:linear-gradient({THINNER[e.fades]},{ramp(e)});`
				elseif e.soft then `background:radial-gradient(closest-side,{ramp(e)});`
				elseif e.fades then `background:linear-gradient({THINNER[e.fades]},{css(e.fill, e.fade)},{css(
					e.fill,
					1
				)});`
				elseif e.low then `background:linear-gradient({css(e.fill, e.fade)},{css(e.low, e.fade)});`
				else `background:{css(e.fill, e.fade)};`
		end
		if e.line then
			box ..= `box-shadow:0 0 0 1px {css(e.line)};`
		end
		if e.round then
			box ..= `border-radius:{e.round}px;`
		end
		local image = picture(e, icons)
		if box ~= "" or image ~= "" then
			table.insert(out, `<i style="{place}{box}">{image}</i>`)
		end
		if e.text and e.text ~= "" then
			-- Roblox measures the whole line.
			local size = (e.size or 14) * (if e.look then 1 / 1.17 else Style.fontScale / 1.52)
			local inset = e.inset or 0
			table.insert(
				out,
				`<p class="{if e.flat or e.fill and not e.picture then "flat" else ""}" style="{place}padding:{inset / 2}px {inset}px;justify-content:{ALIGN[e.align or "left"]};align-items:{DOWN[e.down or "middle"]};color:{css(
					e.colour or Style.text,
					if e.fill or e.picture then 0 else e.fade
				)};font-size:{size}px;{if e.look then "font-family:L;" else ""}font-weight:{if e.bold
					then 700
					else 400};{if e.spaced then `letter-spacing:{size * 0.14}px;` else ""}">{escape(e.text)}</p>`
			)
		end
	end
	return `<!doctype html><meta charset=utf-8><style>{CSS}body\{width:{width}px;height:{height}px;background:{back}}</style>{table.concat(
		out
	)}`
end
