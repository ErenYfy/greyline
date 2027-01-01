--!strict
-- Draws the loading screen without Studio:
--
--   lune run tools/preview/loading <out.html> [raid|hideout] [share] [width] [height] [seconds on the way]
--
-- The page needs the fonts folder that sheet.luau speaks of.
local fs = require("@lune/fs")
local process = require("@lune/process")

local Layout = require("../../src/first/Layout")
local draw = require("./sheet")

local width, height = tonumber(process.args[4]) or 1920, tonumber(process.args[5]) or 1080
local way = tonumber(process.args[6])
local sheet = Layout.solve({
	width = width,
	height = height,
	place = process.args[2] or "raid",
	step = if way
		then (if process.args[2] == "hideout" then "Going home" else "Going to the raid")
		else "Unpacking",
	travel = way ~= nil,
	share = tonumber(process.args[3]) or 0.6,
	passed = way or 7,
	tip = 1,
	skip = false,
})
fs.writeFile(process.args[1], draw(sheet, width, height, "#000"))
