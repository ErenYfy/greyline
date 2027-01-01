--!strict
-- What one sees through night vision, a thermal sight or a visor. Plain numbers;
-- Client/Vision turns them into light and glass.
local Shapes = require("./Shapes")

export type Colour = { number } -- 0 to 255

export type Device = {
	kind: "night" | "thermal",
	tint: Colour,
	noise: number, -- specks at once; better tubes have less
	wide: number, -- width of the picture; its height is 1
	round: number, -- corners: 0.5 is a full circle
}

export type Look = {
	exposure: number, -- added to the light of the world
	lift: number, -- 0 to 255, least light in any shadow
	brightness: number,
	contrast: number,
	mist: number, -- 0 to 255, least light in the mist far away
}

export type Mask = { x: number, y: number, w: number, h: number, corner: number, stroke: number }

local Vision = {}

local GREEN, WHITE = { 150, 255, 140 }, { 205, 232, 255 }

Vision.devices = {
	hp_nvg_b7 = { kind = "night", tint = GREEN, noise = 70, wide = 1, round = 0.5 },
	hp_nvg_m14 = { kind = "night", tint = GREEN, noise = 45, wide = 1, round = 0.5 },
	hp_nvg_d31 = { kind = "night", tint = WHITE, noise = 30, wide = 1.35, round = 0.5 },
	hp_quad18_nvg = { kind = "night", tint = WHITE, noise = 22, wide = 1.8, round = 0.5 },
	hp_thermal_mono = { kind = "thermal", tint = { 235, 240, 245 }, noise = 12, wide = 1.25, round = 0.08 },
} :: { [string]: Device }

-- The same in what a gun can carry.
Vision.sights = {
	optic_thermal = { kind = "thermal", tint = { 235, 240, 245 }, noise = 10, wide = 1, round = 0.5 },
	optic_nv_east = { kind = "night", tint = GREEN, noise = 60, wide = 1, round = 0.5 },
	optic_nv_clip = { kind = "night", tint = GREEN, noise = 35, wide = 1, round = 0.5 },
} :: { [string]: Device }

Vision.SWING = 0.3 -- seconds to swing something down or up
Vision.HEAT = { far = 330, most = 30 } -- studs, and how many people glow at once
local COOLS = 240 -- seconds until a body is as cold as the ground

local HIGH = 0.94 -- of the screen, for the picture in a device
-- Heads and eyes move behind a slit, so it feels wider than it is.
local WIDER = 1.6
local MISTY = 72 -- with more, everything in the town is the same white
local GLIMMER = 20 -- far off the mist glows a little in the tube
local VIEW = 70 -- degrees, up and down, on the screen without a scope

-- The night vision or thermal sight among these worn items.
function Vision.device(worn: { string }): (string?, Device?)
	for _, id in worn do
		if Vision.devices[id] then
			return id, Vision.devices[id]
		end
	end
	return nil, nil
end

-- The worn item with a visor that swings, which can be the helmet itself.
function Vision.visor(worn: { string }): string?
	for _, id in worn do
		local shape = Shapes.get(id)
		if shape and shape.window then
			return id
		end
	end
	return nil
end

-- 1 by day, 0 in the night.
function Vision.daylight(clock: number): number
	return math.clamp(1 - (math.abs(clock - 12) - 5.5) / 2, 0, 1)
end

-- `mist`: the town, where the dark is darker than under the open sky.
function Vision.look(device: Device, daylight: number, mist: boolean?): Look
	if device.kind == "thermal" then
		-- Heat doesn't care about light, so day and night look the same.
		return {
			exposure = 1.1 * (1 - daylight),
			lift = 150,
			brightness = -0.22,
			contrast = -0.25,
			mist = GLIMMER,
		}
	end
	-- By day a tube drowns in light.
	return {
		exposure = 2.5 - 1.5 * daylight,
		lift = if mist then MISTY else 110,
		brightness = 0.1 - 0.04 * daylight,
		contrast = 0.2 - 0.1 * daylight,
		mist = GLIMMER,
	}
end

-- Where the picture is on a screen. Everything around it is black: up to its box
-- with plain boxes, and `stroke` around the round corners.
function Vision.mask(device: Device, width: number, height: number): Mask
	local h = math.floor(height * HIGH)
	local w = math.min(math.floor(h * device.wide), math.floor(width * 0.98))
	h = math.min(h, math.floor(w / device.wide))
	local corner = math.floor(math.min(w, h) * device.round)
	return {
		x = (width - w) // 2,
		y = (height - h) // 2,
		w = w,
		h = h,
		corner = corner,
		stroke = math.ceil(corner * (math.sqrt(2) - 1)) + 2,
	}
end

-- How much of the screen's height a visor hides at the top, and at the bottom.
function Vision.hidden(visor: string): number
	local shape = Shapes.get(visor)
	local window = shape and shape.window
	if window == nil then
		return 0
	end
	local seen = WIDER * math.tan(math.rad(window / 2)) / math.tan(math.rad(VIEW / 2))
	return math.max(0, 1 - seen) / 2
end

-- How hot someone looks: 1 alive, less and less once dead.
function Vision.heat(deadFor: number?): number
	return if deadFor then math.clamp(1 - deadFor / COOLS, 0, 1) else 1
end

return Vision
