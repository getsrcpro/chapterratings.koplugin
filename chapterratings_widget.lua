-- Chapter ratings for Aleph. License: AGPL-3.0.
--[[--
The widget on Aleph's Home, and how it gets there.

Aleph has no way for another plugin to register a widget, so this adds one to
the tables Aleph keeps its own widgets in: the drawing (aleph_board_widgets),
the Add widget sheet (aleph_board_edit) and what a tap does (aleph_browser).
None of Aleph's files are changed, so updating Aleph does not remove it.
]]

local logger = require("logger")

local Store = require("chapterratings_store")

local Widget = {}

Widget.TYPE = "chapter_ratings"

-- The first chapter shown, per book, once the arrows were used. Forgotten
-- when the reader has moved on to another chapter.
local scroll = {}

-- The view of the book Home continues, or nil and why.
local function viewFor(d)
    local book = d and d.continue_reading and d.continue_reading[1]
    if not book then return nil, "none" end
    local authors = type(book.authors) == "table" and table.concat(book.authors, ", ") or nil
    local view = book.md5 and Store.view({ md5 = book.md5, title = book.title, authors = authors },
        require("aleph_chapter_map").load(book.md5), { pct = tonumber(book.progressPercentage) or 0 })
    if not view then return nil, "contents" end
    return view
end

local function firstShown(view, per)
    local s = scroll[view.book.md5]
    if s and s.current == view.current and s.level == view.level then
        return math.max(1, math.min(s.first, view.total))
    end
    return math.floor(((view.current or 1) - 1) / per) * per + 1
end

-- ----------------------------------------------------------------- drawing
local function draw(ctx, w, h)
    local BoardMetrics = require("aleph_board_metrics")
    local BoardUI = require("aleph_board_ui")
    local BoardColour = require("aleph_board_colour")
    local kit = require("aleph_board_widgets").kit
    local Parts = require("chapterratings_parts")
    local INK, px, lh1 = BoardMetrics.INK, BoardMetrics.px, BoardMetrics.lh1
    local text, vstack, hstack, space, flex, icon = BoardUI.text, BoardUI.vstack, BoardUI.hstack, BoardUI.space, BoardUI.flex, BoardUI.icon

    local view, why = viewFor(ctx.d)
    if not view then
        return kit.emptyTile(ctx, w, h, "Chapter ratings", "star", why == "none" and "Open a book to rate its chapters."
            or "Open this book and close it again, and its chapters appear here.")
    end
    local pad = px(12)
    local iw, ih = w - 2 * pad, h - 2 * pad
    local star = BoardColour.icon(ctx, 2).col or "black"

    local function rater(c, rw, rh, right)
        return Parts.rater(c.rating, { w = rw, h = rh, size = px(22), col = star, right = right, action = function(n)
            return { kind = "chapter-rate", key = c.key, rating = n }
        end })
    end

    -- Small: the average alone.
    local function small()
        local s = kit.fillSize(ih - lh1(13) - lh1(12) - px(6), 18, 40)
        local number = Parts.average(view, s, star)
        while number:getSize().w > iw and s > 12 do
            s = s - 2
            number = Parts.average(view, s, star)
        end
        return vstack({ w = w, h = h, pad = pad }, {
            kit.head(iw, "Chapters", nil),
            flex(0),
            number,
            flex(0),
            text(Parts.countText(view), { s = BoardUI.fitSize(Parts.countText(view), { s = 12 }, iw, 10), col = INK.g4, w = iw, data = true }),
        })
    end

    -- One row high: the chapter being read and the average.
    local function single()
        local c = view.chapters[view.current or 1]
        local room = ih - lh1(13)
        local with_title = room >= lh1(13) + px(38)
        return vstack({ w = w, h = h, pad = pad }, {
            kit.head(iw, with_title and (view.book.title or "Chapter ratings") or c.title, Parts.average(view, 13, star), { data = true }),
            flex(0),
            with_title and text(c.title, { s = 13, w = iw, data = true }) or false,
            rater(c, math.min(iw, 6 * Parts.cell()), math.min(px(40), room - (with_title and lh1(13) or 0))),
        })
    end

    -- Taller: the average, then as many chapters as fit, with arrows.
    local function list()
        local wide = iw >= px(430)
        local row_h = wide and px(42) or lh1(13) + px(40)
        local top_h = lh1(13) + px(42)
        local per = math.floor((ih - top_h) / row_h)
        if per < 1 then return nil end
        per = math.min(per, view.total)
        local first = math.max(1, math.min(firstShown(view, per), view.total - per + 1))
        local last = first + per - 1
        local function arrow(name, on, to)
            local glyph = icon(name, px(20), { sw = 2.5, col = on and "black" or "gb" })
            -- The right arrow ends at the tile's margin, like the stars.
            local b = hstack({ w = px(44), h = px(42) }, { flex(0), glyph, name == "chevron-left" and flex(0) or false })
            return BoardUI.hit(b, on and { kind = "chapter-scroll", first = to } or { kind = "noop" })
        end
        local arrows = view.total > per and hstack({}, {
            arrow("chevron-left", first > 1, math.max(1, first - per)),
            arrow("chevron-right", last < view.total, math.min(last + 1, view.total - per + 1)),
        }) or nil
        local number = Parts.average(view, 24, star)
        local count_w = iw - number:getSize().w - px(10) - (arrows and arrows:getSize().w or 0)
        -- "8 of 22 rated", "8/22" beside large type, or nothing.
        local count
        for _, str in ipairs({ Parts.countText(view), view.rated .. "/" .. view.total }) do
            local label = text(str, { s = 12, col = INK.g4 })
            if not count and label:getSize().w <= count_w then count = label else label:free() end
        end
        local items = {
            text(view.book.title or "Chapter ratings", { s = 13, b = true, w = iw, data = true }),
            hstack({ w = iw, h = px(42) }, { number, space(px(10), 1), count or false, flex(0), arrows or false }),
        }
        local gap = math.min(px(10), math.floor((ih - top_h - per * row_h) / math.max(1, per)))
        for i = first, last do
            local c = view.chapters[i]
            items[#items + 1] = space(nil, gap)
            if wide then
                local stars = rater(c, 6 * Parts.cell(), row_h, true)
                local tw = iw - stars:getSize().w - px(10)
                items[#items + 1] = hstack({ w = iw, h = row_h }, { text(c.title, { s = 14, b = c.current, w = tw, data = true }), space(px(10), 1), stars })
            else
                items[#items + 1] = vstack({ w = iw, h = row_h }, { text(c.title, { s = 13, b = c.current, w = iw, data = true }), rater(c, math.min(iw, 6 * Parts.cell()), px(40)) })
            end
        end
        items[#items + 1] = flex(0)
        return vstack({ w = w, h = h, pad = pad }, items)
    end

    if iw < px(150) then return small() end
    return list() or single()
end

-- ------------------------------------------------------------ on Home's taps
-- Draws only this widget again, where it stands. Building all of Home for
-- each star would keep a slow e-reader's tap waiting.
local function redraw(browser)
    if browser.closed or browser.mode ~= "home" then return end
    local ctx, done = browser._board_ctx, false
    if ctx and not browser:boardEditing() then
        local ok, err = pcall(function()
            local UIManager = require("ui/uimanager")
            for _, entry in ipairs(browser._board_tiles or {}) do
                if entry.item.type == Widget.TYPE then
                    -- Under a wallpaper the tile is inside a see-through layer.
                    local tile = entry.tile
                    while tile and not tile.item do tile = tile[1] end
                    local fresh = browser:boardBuildTile(ctx, entry.item, entry.w, entry.h, false)
                    local old = tile[1]
                    tile[1], tile.hits = fresh[1], fresh.hits
                    if old and old.free then old:free() end
                    UIManager:setDirty(browser, "ui", tile.dimen)
                    done = true
                end
            end
        end)
        if not ok then
            done = false
            logger.warn("Chapter ratings: widget not redrawn in place:", err)
        end
    end
    if not done then browser:updateItems() end
end

local function homeView(browser)
    local ctx = browser._board_ctx
    return ctx and viewFor(ctx.d)
end

local function hookBrowser(Browser)
    if Browser._chapter_ratings then return end
    Browser._chapter_ratings = true
    local A = Browser.BOARD_ACTIONS
    A["chapter-rate"] = function(self, a)
        local view = homeView(self)
        if not view then return end
        -- The chapters on screen stay where they are.
        Store.rate(view, a.key, a.rating)
        redraw(self)
    end
    A["chapter-scroll"] = function(self, a)
        local view = homeView(self)
        if not view then return end
        scroll[view.book.md5] = { first = a.first, current = view.current, level = view.level }
        redraw(self)
    end
    A["chapter-ratings"] = function(self)
        if not homeView(self) then return end
        require("chapterratings_page").open(function() return homeView(self) end, function(changed)
            if changed then redraw(self) end
        end)
    end
    local original = Browser.boardItemAction
    Browser.boardItemAction = function(self, item, d)
        if item.type == Widget.TYPE then
            if viewFor(d) then return { kind = "chapter-ratings" } end
            -- Nothing to rate yet: open the book, if there is one.
            local lead = d.continue_reading and d.continue_reading[1]
            return lead and { kind = "book", book = lead, resume = true } or nil
        end
        return original(self, item, d)
    end
end

local function hookBoard()
    local BoardWidgets = require("aleph_board_widgets")
    local BoardEdit = require("aleph_board_edit")
    if rawget(BoardWidgets.W, Widget.TYPE) then return end
    assert(type(BoardWidgets.kit) == "table" and type(BoardEdit.LIBRARY) == "table", "Aleph's widget tables have changed")
    rawset(BoardWidgets.W, Widget.TYPE, draw)
    rawset(BoardWidgets.SIG, Widget.TYPE, function() return Store.revision() end)
    require("aleph_board_colour").HUE[Widget.TYPE] = "gold"
    table.insert(BoardEdit.LIBRARY, 1, {
        type = Widget.TYPE, new = true, tab = "reading", sizes = { "L", "XL", "M", "S" },
        name = function() return "Chapter ratings" end,
        desc = function() return "Rate each chapter 0 to 5, with the book's average" end,
    })
end

local function hook(Browser)
    local ok, err = pcall(function()
        assert(type(Browser.BOARD_ACTIONS) == "table" and type(Browser.boardItemAction) == "function", "Aleph's Home has changed")
        hookBoard()
        hookBrowser(Browser)
    end)
    if not ok then logger.warn("Chapter ratings: widget not added to Aleph's Home:", err) end
end

-- Aleph loads its Home when it is first opened. The widget is added at that
-- moment, so a KOReader that only opens books never loads Home for it.
function Widget.install()
    local MODULE = "aleph_browser"
    if package.loaded[MODULE] then return hook(package.loaded[MODULE]) end
    if package.preload[MODULE] then return end
    local path = package.searchpath(MODULE, package.path)
    if not path then return end
    package.preload[MODULE] = function(name)
        local Browser = assert(loadfile(path))(name)
        hook(Browser)
        return Browser
    end
end

return Widget
