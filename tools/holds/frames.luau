--!strict
-- Writes the moments of moments.luau as JSON for touch.py.
--
--   lune run tools/holds/frames.luau <shapes.json> <out.json>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local moments = require("./moments")

local shapes = serde.decode("json", fs.readFile(assert(process.args[1], "no shapes.json")))
fs.writeFile(assert(process.args[2], "no out.json"), serde.encode("json", moments(shapes)))
