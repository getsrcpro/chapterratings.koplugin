-- Chapter ratings for Aleph. License: AGPL-3.0.
--[[--
What was rated, and the chapters there are to rate.

Ratings are kept per book, by the file's partial MD5 (the same key Aleph and
KOReader's statistics use), in settings/chapter_ratings.lua. Within a book a
chapter is known by its title and which one of that title it is, not by its
page: pages change with the font size, titles do not.

A "map" is a book's table of contents as Aleph saves it when a book closes
(aleph_chapter_map.lua): { pages = n, entries = { { t = title, p = page,
d = depth }, ... } }.
]]

local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")

local Store = {}

Store.MAX = 5
Store.FILE = DataStorage:getSettingsDir() .. "/chapter_ratings.lua"

-- A level of the contents with at least this many entries reads as chapters.
local ENOUGH = 6

local db
local revision = 0

local function books()
    if not db then db = LuaSettings:open(Store.FILE) end
    local all = db:readSetting("books")
    if type(all) ~= "table" then
        all = {}
        db:saveSetting("books", all)
    end
    return all
end

function Store.flush()
    if db then db:flush() end
end

-- Goes up with every change, so what is drawn can tell it is out of date.
function Store.revision() return revision end

-- ------------------------------------------------------------- the contents
local function lower(s)
    local ok, out = pcall(function() return require("ffi/utf8proc").lowercase(s) end)
    return ok and type(out) == "string" and out or s:lower()
end

-- Entries that are not chapters. Whole titles only, so a chapter called
-- "The Cover Story" stays. One that has a rating is always shown.
local NOT_CHAPTERS = {}
for title in ([[
cover|front cover|back cover|title page|titlepage|title|half title|half title page|halftitle|copyright|copyright page|copyright notice|
contents|table of contents|toc|dedication|acknowledgments|acknowledgements|about the author|about the authors|
about the publisher|also by the author|colophon|index|landmarks|newsletter|
okładka|strona tytułowa|karta tytułowa|strona redakcyjna|prawa autorskie|spis treści|dedykacja|podziękowania|
o autorze|o autorce|o autorach|kolofon|indeks
]]):gmatch("[^|\n]+") do NOT_CHAPTERS[title] = true end

local CHAPTER_WORDS = { "chapter", "rozdział", "kapitel", "chapitre", "capítulo", "capitolo", "hoofdstuk", "глава", "розділ" }
local PART_WORDS = { "part", "book", "volume", "część", "księga", "tom", "teil", "partie", "parte", "deel", "часть" }

local function startsWith(title, words)
    for _, word in ipairs(words) do
        if title:sub(1, #word) == word then
            local after = title:sub(#word + 1, #word + 1)
            if after == "" or after:match("[%s%p%d]") then return true end
        end
    end
    return false
end

local function isExtra(title)
    title = lower(title)
    return NOT_CHAPTERS[title] == true or title:match("^also by ") ~= nil
end

local function valid(map)
    return type(map) == "table" and type(map.entries) == "table" and #map.entries > 0
        and (tonumber(map.pages) or 0) > 0
end
Store.valid = valid

local function deepest(map)
    local max = 1
    for _, e in ipairs(map.entries) do max = math.max(max, e.d or 1) end
    return max
end

-- The level of the contents that reads as chapters: the first one with
-- entries called "Chapter …", else the first with enough entries that are
-- not parts or volumes, else the deepest.
function Store.guessLevel(map)
    local max = deepest(map)
    for level = 1, max do
        local count, parts = 0, 0
        for _, e in ipairs(map.entries) do
            local depth = e.d or 1
            local title = lower(e.t or "")
            if depth <= level and not isExtra(title) then
                count = count + 1
                if depth == level then
                    if startsWith(title, CHAPTER_WORDS) then return level end
                    if startsWith(title, PART_WORDS) then parts = parts + 1 end
                end
            end
        end
        if count >= ENOUGH and (parts < 2 or level == max) then return level end
    end
    return max
end

-- ------------------------------------------------------------------ a book
local function round1(n) return math.floor(n * 10 + 0.5) / 10 end

--[[--
Everything there is to show about a book's chapters.

book: { md5, title, authors }. map: its contents, or nil for the copy kept
with its ratings. pos: where the reader is, as { page = n } or { pct = 0-100 }.

Returns nil without a table of contents, else:
  rows      every entry down to the chosen level: { key, title, depth, page,
            heading (true: only a title over the chapters below it), rating }
  chapters  the rows that can be rated
  current   index in chapters of the one being read, or nil
  rated, total, average (nil until one is rated), level, levels
]]
function Store.view(book, map, pos)
    if not book or not book.md5 then return nil end
    local saved = books()[book.md5]
    if not valid(map) then map = saved and saved.map end
    if not valid(map) then return nil end
    local ratings = saved and saved.ratings or {}
    local levels = deepest(map)
    local level = math.max(1, math.min(levels, saved and saved.level or Store.guessLevel(map)))

    local function collect(with_extras)
        local rows, seen = {}, {}
        for i, e in ipairs(map.entries) do
            local title = e.t ~= nil and e.t ~= "" and tostring(e.t) or "Untitled"
            -- Counted over the whole contents, so a key is the same at every level.
            seen[title] = (seen[title] or 0) + 1
            local depth = e.d or 1
            if depth <= level then
                local key = title .. "#" .. seen[title]
                local rating = tonumber(ratings[key])
                local child = map.entries[i + 1]
                local heading = depth < level and child ~= nil and (child.d or 1) > depth
                if with_extras or heading or rating or not isExtra(title) then
                    rows[#rows + 1] = { key = key, title = title, depth = depth, page = e.p,
                        heading = heading or nil, rating = not heading and rating or nil }
                end
            end
        end
        return rows
    end
    local function chaptersOf(rows)
        local out = {}
        for _, row in ipairs(rows) do if not row.heading then out[#out + 1] = row end end
        return out
    end
    local rows = collect(false)
    local chapters = chaptersOf(rows)
    -- Nothing but covers and the like: show those after all.
    if #chapters == 0 then
        rows = collect(true)
        chapters = chaptersOf(rows)
    end
    if #chapters == 0 then return nil end

    local page = pos and (pos.page or pos.pct and pos.pct / 100 * map.pages + 1)
    local current
    local rated, sum = 0, 0
    for i, c in ipairs(chapters) do
        c.index = i
        if page and c.page and c.page <= page + 0.001 then current = i end
        if c.rating then rated, sum = rated + 1, sum + c.rating end
    end
    if current then chapters[current].current = true end
    return {
        book = book, map = map, rows = rows, chapters = chapters, current = current,
        rated = rated, total = #chapters, average = rated > 0 and round1(sum / rated) or nil,
        level = level, levels = levels,
    }
end

local function entryFor(view)
    local all = books()
    local e = all[view.book.md5]
    if type(e) ~= "table" then
        e = { ratings = {} }
        all[view.book.md5] = e
    end
    e.ratings = type(e.ratings) == "table" and e.ratings or {}
    e.title, e.authors = view.book.title or e.title, view.book.authors or e.authors
    -- A copy of the contents: Aleph keeps only the latest 24 books'.
    e.map = { pages = view.map.pages, entries = view.map.entries }
    return e
end

-- Rates a chapter 0 to 5. The rating it already has takes it away again.
function Store.rate(view, key, value)
    value = math.max(0, math.min(Store.MAX, math.floor(tonumber(value) or 0)))
    local e = entryFor(view)
    if e.ratings[key] == value then e.ratings[key] = nil else e.ratings[key] = value end
    e.updated = os.time()
    revision = revision + 1
    Store.flush()
end

function Store.setLevel(view, level)
    entryFor(view).level = level
    revision = revision + 1
    Store.flush()
end

function Store._reset()
    db = nil
    revision = revision + 1
end

return Store
