--!strict
-- Menus are made for 1920 x 1080. On a phone their letters would be 5 pixels
-- high, so a page gets bigger than the screen there and can be moved around.
local Zoom = {}

Zoom.SMALLEST = 0.62 -- share of the full size at which letters can still be read
local EDGE = 44 -- pixels from the edge where something carried moves the page

function Zoom.scale(width: number, height: number): number
	return math.max(Zoom.SMALLEST, math.min(width / 1920, height / 1080))
end

-- How big a page has to be on this screen, in pixels.
function Zoom.page(width: number, height: number): (number, number)
	local grow = Zoom.scale(width, height) / math.min(width / 1920, height / 1080)
	return math.floor(width * grow + 0.5), math.floor(height * grow + 0.5)
end

-- How far a page is moved, kept on the screen.
function Zoom.keep(pan: number, page: number, screen: number): number
	return math.clamp(pan, 0, math.max(0, page - screen))
end

-- -1, 0 or 1: where the page should go when something is carried to its edge.
function Zoom.pull(at: number, screen: number): number
	return if at < EDGE then -1 elseif at > screen - EDGE then 1 else 0
end

return Zoom
