--!strict
-- Draws a sheet (Shared/Menu/Sheet) as a web page, the way client/SheetView does
-- in the game. Used by the other previews.
--
-- The game's font comes with Roblox; for the pictures put the npm package
-- @fontsource/titillium-web next to the pages, unpacked as "fonts". Item
-- pictures are taken from `icons`, a folder with <item id>.png.
local fs = require("@lune/fs")
local harness = require("../../tests/harness")
local Style = harness.shared("Menu/Style")

local ALIGN = { left = "flex-start", right = "flex-end", middle = "center" }
local DOWN = { top = "flex-start", middle = "center", bottom = "flex-end" }
local CSS = [[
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

local function escape(text: string): string
	return (string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"))
end

local function picture(e: any, icons: string?): string
	if e.picture == nil or icons == nil or not fs.isFile(`{icons}/{e.picture}.png`) then
		return ""
	end
	local share = 1 - (e.pad or 0)
	local w, h = e.w * share, e.h * share
	if e.turned then
		w, h = h, w
	end
	local turn = if e.turned then "transform:rotate(-90deg);" else ""
	return `<img src="file://{icons}/{e.picture}.png" style="object-fit:contain;width:{w}px;height:{h}px;left:{(e.w - w) / 2}px;top:{(e.h - h) / 2}px;opacity:{1 - (e.fade or 0)};{turn}">`
end

-- `back` is the css background behind it all.
return function(sheet: { any }, width: number, height: number, back: string, icons: string?): string
	local out = {}
	for _, e in sheet do
		local place = `left:{e.x}px;top:{e.y}px;width:{e.w}px;height:{e.h}px;`
		if e.turn then
			place ..= `transform:rotate({e.turn}deg);`
		end
		local box = ""
		if e.fill then
			box ..= if e.low
				then `background:linear-gradient({css(e.fill, e.fade)},{css(e.low, e.fade)});`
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
			local size = (e.size or 14) * Style.fontScale / 1.52 -- Roblox measures the whole line
			local inset = e.inset or 0
			table.insert(
				out,
				`<p class="{if e.fill and not e.picture then "flat" else ""}" style="{place}padding:{inset / 2}px {inset}px;justify-content:{ALIGN[e.align or "left"]};align-items:{DOWN[e.down or "middle"]};color:{css(
					e.colour or Style.text,
					if e.fill or e.picture then 0 else e.fade
				)};font-size:{size}px;font-weight:{if e.bold then 700 else 400};{if e.spaced
					then `letter-spacing:{size * 0.14}px;`
					else ""}">{escape(e.text)}</p>`
			)
		end
	end
	return `<!doctype html><meta charset=utf-8><style>{CSS}body\{width:{width}px;height:{height}px;background:{back}}</style>{table.concat(
		out
	)}`
end
