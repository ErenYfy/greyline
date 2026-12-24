--!strict
-- Sound ids per gun. An empty id is silent until its file is on Roblox.
-- Several `shot` takes keep automatic fire from sounding like a loop.
export type Set = {
	shot: { string },
	far: { string },
	magOut: string,
	magOutLoaded: string,
	magIn: string,
	boltRelease: string,
	dry: string,
	selector: string,
	volume: number,
}

local sounds: { [string]: Set } = {
	ar556 = {
		shot = {},
		far = {},
		magOut = "",
		magOutLoaded = "",
		magIn = "",
		boltRelease = "",
		dry = "",
		selector = "",
		volume = 1,
	},
}

return sounds
