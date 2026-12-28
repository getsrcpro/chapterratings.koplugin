-- Chapter ratings for Aleph. License: AGPL-3.0.
-- What the Home widget and the full page both draw, with Aleph's own parts.

local CenterContainer = require("ui/widget/container/centercontainer")
local Geom = require("ui/geometry")

local BoardMetrics = require("aleph_board_metrics")
local BoardUI = require("aleph_board_ui")

local INK = BoardMetrics.INK
local px = BoardMetrics.px
local text, hstack, flex, icon = BoardUI.text, BoardUI.hstack, BoardUI.flex, BoardUI.icon

local Parts = {}

-- The width of one star with the gap after it. Smaller sets the stars closer,
-- but also makes each a smaller target for a finger.
function Parts.cell() return px(30) end

-- A plain ring, drawn like Aleph's other icons so it matches the stars.
local RING = "chapterratings-ring"
require("aleph_icon_data")[RING] = { { "circle", { cx = "12", cy = "12", r = "10" } } }

--[[--
0 ☆☆☆☆☆: six targets in a row. The 0 has a target of its own because "rated
0" and "not rated" are different things: a chapter rated 0 counts in the
average, one not rated does not.

o: w (the row's width), h, size (of a star), col (the filled stars' colour),
right (the last star ends at the row's right edge; else the 0 starts at its left),
action (function(n) returning the tap's action).
]]
function Parts.rater(rating, o)
    local cell = math.floor(o.w / 6)
    local size = math.min(o.size, cell - px(4))
    local cells = {}
    for n = 0, 5 do
        local mark
        if n == 0 then
            local on = rating == 0
            mark = BoardUI.overlay(size, size, {
                { widget = icon(RING, size, { sw = 1.75, col = on and "black" or "g8", fill = on }) },
                { widget = CenterContainer:new{ dimen = Geom:new{ w = size, h = size },
                    text("0", { s = 12, b = true, col = on and INK.white or INK.g4 }) } },
            })
        elseif rating and n <= rating then
            mark = icon("star", size, { sw = 1.75, col = o.col or "black", fill = true })
        else
            mark = icon("star", size, { sw = 1.75, col = "g8" })
        end
        cells[#cells + 1] = BoardUI.hit(hstack({ w = cell, h = o.h }, { o.right and flex(0) or false, mark, not o.right and flex(0) or false }), o.action(n))
    end
    return hstack({ w = 6 * cell, h = o.h }, cells)
end

-- "4.2 ★" at size s; an empty star alone before the first rating.
function Parts.average(view, s, col)
    local on = view.average ~= nil
    return hstack({ gap = px(4) }, {
        on and text(string.format("%.1f", view.average), { s = s, b = true }) or false,
        icon("star", px(math.floor(s * 0.8 + 0.5)), { sw = 1.75, col = on and (col or "black") or "g8", fill = on }),
    })
end

function Parts.countText(view)
    if view.rated == 0 then return "Not rated yet" end
    return string.format("%d of %d rated", view.rated, view.total)
end

return Parts
