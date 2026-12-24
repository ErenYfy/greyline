--!strict
-- Things on the map that lie loose: shots, blasts and boots send them flying.
-- They stay asleep, and cost nothing, until something touches them.
export type Kind = {
	kilos: number,
	kicked: boolean?, -- light enough that a boot moves it
	breaks: string?, -- bursts when shot; the effect it leaves
	sound: string, -- in sounds/world/parts/loose, when it lands on something
	rolls: ("can" | "glass" | "soft")?, -- the sound of it rolling on
}

local Loose: { [string]: Kind } = {
	soda_bottle = { kilos = 0.5, kicked = true, breaks = "bottle", sound = "bottle", rolls = "glass" },
	water_bottle = { kilos = 0.7, kicked = true, sound = "plastic", rolls = "soft" },
	tin_can = { kilos = 0.2, kicked = true, sound = "can", rolls = "can" },
	small_box = { kilos = 1.2, kicked = true, sound = "box" },
	bucket = { kilos = 0.9, kicked = true, sound = "bucket" },
	cone = { kilos = 2.5, kicked = true, sound = "cone" },
	office_chair = { kilos = 14, sound = "chair", rolls = "soft" },
	tyre = { kilos = 9, sound = "tyre", rolls = "soft" },
}

return Loose
