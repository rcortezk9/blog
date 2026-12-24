# Two-Section Site: Posts and Daily Reading

Date: 2026-12-24
Status: Approved in conversation

## Goal

Pare the site down to the blog and the daily Bible reading.

## Design

- Menu: Posts, Daily Reading, theme toggle. Nothing else.
- Home page: a card for the newest reading (date, passage, link) at the top,
  then the intro, then posts. No book notes.
- Removed: Books, Series, Wiki, Prayer Book, and the book-chapter audio.
  The Israel series stays as ordinary posts with its previous/next links.
- Old URLs under the removed sections go to the home page. GitHub Pages has no
  server-side redirects, so `404.html` does it; other bad URLs get a normal
  "not found" page.
- Existing reading pages have the menu links removed.

## Approaches

1. **Card reads the generated page at build time (chosen).** Hugo pulls
   `data-date` and `.refs` out of `static/daily-reading/index.html`. The
   reading generator needs no change.
2. Generator writes a data file for Hugo. Cleaner, but needs the generator changed.
3. Rebuild readings as Hugo content. Best long term; belongs with automation.

## Details

- The card is headed "Latest Reading", and a small script changes that to
  "Today's Reading" when the date is the visitor's today, so a skipped day is
  never mislabelled.
- If the reading page is missing or its markup changes, the card is left out
  and the build still succeeds.
- The reading generator has its own copy of the menu. Until it is updated,
  a rule in `daily-reading.css` hides the four retired links on new pages.

## Out of scope

Automating the daily reading; rewriting git history; the `my-prayer-book` repo.
