--!strict
-- Things on the map that lie loose: shots, blasts and boots send them flying.
-- They stay asleep, and cost nothing, until something touches them.
export type Kind = {
	kilos: number,
	kicked: boolean?, -- light enough that a boot moves it
	breaks: string?, -- bursts when shot; the effect it leaves
}

local Loose: { [string]: Kind } = {
	beer_bottle = { kilos = 0.5, kicked = true, breaks = "bottle" },
	water_bottle = { kilos = 0.7, kicked = true },
	tin_can = { kilos = 0.2, kicked = true },
	small_box = { kilos = 1.2, kicked = true },
	bucket = { kilos = 0.9, kicked = true },
	cone = { kilos = 2.5, kicked = true },
	office_chair = { kilos = 14 },
	tyre = { kilos = 9 },
}

return Loose
