-- Chapter ratings for Aleph. License: AGPL-3.0.
--[[--
The full page: the book's average, then every chapter with its stars.
Opens on the chapter being read. Swipes, page keys and the arrows turn it.
]]

local Device = require("device")
local UIManager = require("ui/uimanager")

local BoardMetrics = require("aleph_board_metrics")
local BoardUI = require("aleph_board_ui")
local MenuPage = require("aleph_menu_page")
local MenuUI = require("aleph_menu_ui")
local TextPages = require("aleph_text_pages")

local Parts = require("chapterratings_parts")
local Store = require("chapterratings_store")

local INK = BoardMetrics.INK
local px = BoardMetrics.px
local text, vstack, hstack, space, flex = BoardUI.text, BoardUI.vstack, BoardUI.hstack, BoardUI.space, BoardUI.flex

local Page = {}

local function turn(page, delta)
    local to = math.max(1, math.min(page.count or 1, (page.index or 1) + delta))
    if to == page.index then return end
    page.index = to
    page:refresh(Device:hasEinkScreen() and "partial" or "ui")
end

-- Whether a row holds title and stars side by side, and how tall it is.
local function shape(iw)
    if iw >= px(430) then return { wide = true, row_h = px(48), rater_w = 6 * Parts.cell(), rater_h = px(48) } end
    return { wide = false, row_h = px(70), rater_w = math.min(iw, 6 * Parts.cell()), rater_h = px(42) }
end

local function chapterRow(row, iw, sh)
    local function action(n) return { kind = "rate", key = row.key, rating = n } end
    local rater = Parts.rater(row.rating, { w = sh.rater_w, h = sh.rater_h, size = px(24), right = sh.wide, action = action })
    local o = { s = 15, b = row.current, data = true }
    if sh.wide then
        local gap = px(12)
        o.w = iw - gap - rater:getSize().w
        return hstack({ w = iw, h = sh.row_h }, { text(row.title, o), space(gap, 1), rater })
    end
    o.w = iw
    return vstack({ w = iw, h = sh.row_h }, { flex(0), text(row.title, o), rater })
end

local function headingRow(row, iw, sh)
    return vstack({ w = iw, h = sh.row_h }, { flex(0), text(row.title, { s = 13, b = true, col = INK.g4, w = iw, data = true }), space(nil, px(8)) })
end

local function summary(view, w)
    local iw = MenuUI.rowsIn(w)
    local left = Parts.average(view, 34)
    local gap = px(16)
    local tw = iw - left:getSize().w - gap
    return MenuUI.card(w, {
        hstack({ w = iw, h = px(76) }, {
            left, space(gap, 1),
            vstack({ w = tw }, {
                text("Book average", { s = 15, b = true, w = tw }),
                text(view.rated == 0 and "Tap the stars to rate a chapter"
                    or string.format("%d of %d chapters rated", view.rated, view.total), { s = 13, col = INK.g4, w = tw, data = true }),
            }),
        }),
    })
end

-- Books with parts, chapters and sections: which of them to rate.
local function levelPicker(view, w)
    if view.levels < 2 then return nil end
    local names = {}
    for i = 1, math.min(view.levels, 4) do names[i] = tostring(i) end
    local label = text("Contents level to rate", { s = 13, col = INK.g4 })
    local seg = MenuUI.segmented(math.min(px(52) * #names, w - label:getSize().w - px(12)), names, view.level, function(i) return { kind = "level", level = i } end)
    return hstack({ w = w, h = px(44) }, { label, flex(px(8)), seg })
end

local function build(page, sw, sh)
    local view = page.load()
    page.view = view
    local mx = MenuUI.mx()
    local w = sw - 2 * mx
    local top, bottom = px(6), px(8)
    local header = MenuUI.pageHeader(w, "Chapter ratings", { sub = view.book.title or "", sub_data = true })
    local items = { header, space(nil, px(8)), summary(view, w) }
    local used = top + bottom + header:getSize().h + px(8) + items[3]:getSize().h
    local levels = levelPicker(view, w)
    if levels then
        items[#items + 1] = space(nil, px(8))
        items[#items + 1] = levels
        used = used + px(8) + levels:getSize().h
    end
    items[#items + 1] = space(nil, px(10))
    used = used + px(10) + px(8) + px(40)

    local iw = MenuUI.rowsIn(w)
    local s = shape(iw)
    local per = math.max(1, math.floor((sh - used - 2 * MenuUI.line()) / (s.row_h + MenuUI.hair())))
    page.count = math.max(1, math.ceil(#view.rows / per))
    if not page.index then
        page.index = 1
        for i, row in ipairs(view.rows) do if row.current then page.index = math.ceil(i / per) end end
    end
    page.index = math.max(1, math.min(page.count, page.index))

    local rows = {}
    for i = (page.index - 1) * per + 1, math.min(#view.rows, page.index * per) do
        local row = view.rows[i]
        if #rows > 0 then rows[#rows + 1] = BoardUI.rect(iw, MenuUI.hair(), INK.gb) end
        rows[#rows + 1] = row.heading and headingRow(row, iw, s) or chapterRow(row, iw, s)
    end
    items[#items + 1] = MenuUI.card(w, rows)
    items[#items + 1] = flex(px(8))
    items[#items + 1] = page.count > 1 and TextPages.pager(w, page.index, page.count) or space(nil, px(40))
    return vstack({ w = sw, h = sh, pad = { top, mx, bottom, mx }, top = true }, items)
end

-- load: function() returning the view (chapterratings_store.lua), asked again
-- after every change. on_close: called when the page goes, with true if
-- something was changed.
function Page.open(load, on_close)
    BoardMetrics.refresh()
    local before = Store.revision()
    local page = MenuPage:new{
        name = "aleph_chapter_ratings",
        load = load,
        build = build,
        on_action = function(p, a)
            if a.kind == "page" then
                turn(p, a.delta)
            elseif a.kind == "rate" then
                Store.rate(p.view, a.key, a.rating)
                p:refresh("ui")
            elseif a.kind == "level" and a.level ~= p.view.level then
                Store.setLevel(p.view, a.level)
                p.index = nil
                p:refresh("ui")
            end
            return true
        end,
        on_swipe = function(p, ges)
            if ges.direction == "west" then turn(p, 1) return true end
            if ges.direction == "east" then turn(p, -1) return true end
            return false
        end,
        on_page_key = function(p, delta) turn(p, delta) end,
        on_close = function() if on_close then on_close(Store.revision() ~= before) end end,
    }
    UIManager:show(page, "ui")
    return page
end

return Page
