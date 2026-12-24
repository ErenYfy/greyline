--!strict
-- Writes the moments of moments.luau as JSON for touch.py.
--
--   lune run tools/holds/frames.luau <sizes.json> <out.json>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local moments = require("./moments")

local sizes = serde.decode("json", fs.readFile(assert(process.args[1], "no sizes.json")))
fs.writeFile(assert(process.args[2], "no out.json"), serde.encode("json", moments(sizes)))
