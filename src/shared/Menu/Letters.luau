--!strict
-- How wide words are in the letters of the menus (Roboto Condensed), measured
-- from the font: hundredths of the size they are written in.
local WIDTHS: { [number]: string } = {
	[16] = "',",
	[20] = " :;ijl|",
	[22] = "!-.I[]",
	[26] = "(`rt{}",
	[28] = '")f',
	[32] = "/\\^",
	[36] = "*?vy_",
	[39] = "<ksxz>=",
	[41] = "Lace",
	[43] = "$+0123456789EFJbdghnopqu",
	[45] = "STYZ",
	[47] = "#&BKR",
	[49] = "CDPUVX",
	[51] = "AG~",
	[53] = "NOQ%H",
	[57] = "w",
	[66] = "Mm@W",
}
local OTHER = 45

local each: { [string]: number } = {}
for wide, letters in WIDTHS do
	for letter in string.gmatch(letters, ".") do
		each[letter] = wide / 100
	end
end

local Letters = {}

function Letters.width(text: string, size: number): number
	local wide = 0
	for letter in string.gmatch(text, utf8.charpattern) do
		wide += each[letter] or OTHER / 100
	end
	return wide * size
end

return Letters
