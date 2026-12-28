-- Chapter ratings for Aleph. License: AGPL-3.0.
--[[--
Rates the chapters of a book from 0 to 5 and shows the book's average, as a
widget on Aleph's Home and as a page that opens from a book.
]]

local Dispatcher = require("dispatcher")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local logger = require("logger")

local Store = require("chapterratings_store")

local ChapterRatings = WidgetContainer:extend{
    name = "chapterratings",
    is_doc_only = false,
    -- KOReader's plugin manager offers to delete this with the plugin.
    settings_file = Store.FILE,
}

local function hasAleph()
    return package.searchpath("aleph_board_widgets", package.path) ~= nil
end

local function say(message)
    UIManager:show(InfoMessage:new{ text = message })
end

function ChapterRatings:init()
    self.ui.menu:registerToMainMenu(self)
    Dispatcher:registerAction("chapter_ratings", { category = "none", event = "ShowChapterRatings", title = "Chapter ratings", general = true })
    if hasAleph() then
        local ok, err = pcall(function() require("chapterratings_widget").install() end)
        if not ok then logger.warn("Chapter ratings: not added to Aleph:", err) end
    end
end

function ChapterRatings:addToMainMenu(items)
    items.chapter_ratings = {
        text = "Chapter ratings",
        sorting_hint = "tools",
        callback = function() self:onShowChapterRatings() end,
    }
end

-- The open book: its contents as they are now.
local function fromReader(ui)
    local md5 = ui.doc_settings:readSetting("partial_md5_checksum") or require("util").partialMD5(ui.document.file)
    local props = ui.doc_props or {}
    local book = { md5 = md5, title = props.display_title or props.title, authors = props.authors }
    local map = require("aleph_chapter_map").capture(ui)
    return function() return Store.view(book, map, { page = ui:getCurrentPage() }) end
end

-- No book open: the one read last.
local function fromHistory()
    local item = (require("readhistory").hist or {})[1]
    if not item or not item.file then return nil end
    local ds = require("docsettings"):open(item.file)
    local md5 = ds:readSetting("partial_md5_checksum")
    if not md5 then return nil end
    local props = ds:readSetting("doc_props") or {}
    local title = props.title ~= "" and props.title or item.text
    local pct = (tonumber(ds:readSetting("percent_finished")) or 0) * 100
    return function()
        return Store.view({ md5 = md5, title = title, authors = props.authors }, require("aleph_chapter_map").load(md5), { pct = pct })
    end
end

function ChapterRatings:onShowChapterRatings()
    if not hasAleph() then
        say("Chapter ratings needs the Aleph plugin. Install it, turn it on and restart KOReader.")
        return true
    end
    local reading = self.ui.document ~= nil
    local ok, load = pcall(reading and fromReader or fromHistory, self.ui)
    if not ok then
        logger.warn("Chapter ratings: could not read the chapters:", load)
        load = nil
    end
    if not load or not load() then
        say(reading and "This book has no table of contents, so there are no chapters to rate."
            or "Open a book and close it again, and its chapters appear here.")
        return true
    end
    require("chapterratings_page").open(load, function(changed)
        -- Opened over Home from the menu or a gesture: its widget follows.
        local aleph = self.ui.aleph
        local browser = aleph and aleph.browser
        if changed and browser and not browser.closed and browser.mode == "home" then browser:updateItems() end
    end)
    return true
end

function ChapterRatings:onFlushSettings()
    Store.flush()
end

return ChapterRatings
