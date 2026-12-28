# Chapter ratings for Aleph

Rate every chapter of a book from 0 to 5 and see the book's average. It adds a **Chapter ratings** widget to the Home screen of [Aleph](https://github.com/lara-2-ko/aleph.koplugin) for KOReader.

![The widget at several sizes](screenshot.png)

Tested with Aleph 1.5.18 and KOReader 2026.07 (desktop build). Aleph is required.

## Install

**With [AppStore](https://github.com/omer-faruq/appstore.koplugin):** refresh the plugin list, find `chapterratings.koplugin` and tap **Install**.

**By hand:** download `chapterratings.koplugin.zip` from Releases, unzip it and copy the `chapterratings.koplugin` folder into KOReader's `plugins` folder, next to `aleph.koplugin`.

Then restart KOReader. On Aleph's Home, hold any widget and tap **Add widget**. **Chapter ratings** is the first one under **New** and **Reading**.

## Use

- The widget shows the book you read last. Tap a star for 1 to 5, or the circle for 0. Tap the same rating again to remove it.
- The average counts rated chapters only. A chapter rated 0 counts; one not rated does not.
- The arrows move through the chapters. Tap the title or the average to open the full list.
- While reading: **Tools > Chapter ratings**, or give the action **Chapter ratings** a gesture.
- In books with parts, **Contents level to rate** chooses between parts, chapters and sections.
- Covers, copyright pages and the like are left out.

A book's chapters reach Home when you close the book, so open and close a book once if the widget says it has none.

## Where ratings are kept

In `settings/chapter_ratings.lua`, by book file and chapter title. Changing the font or updating Aleph does not affect them. Editing the book file itself (for example, in Calibre) makes it a new book to KOReader.

## License

AGPL-3.0, as Aleph.
