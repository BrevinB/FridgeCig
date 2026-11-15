# FridgeCig weekly Instagram planner

Every Sunday, `~/Developer/insta-scheduler/weekly/app_week.sh fridgecig` runs a headless
Claude with this file as its instructions. Claude can only read; it replies with the whole
week as **one JSON object**. The script saves it as `screenshots/marketing/weekly/<monday>/plan.json`
plus one HTML file per slide, and `weekly/make_week.py` renders them with headless Chrome
into `screenshots/marketing/queue/<monday>-weekly.yaml`. A visual check runs last; flagged
posts are held.

## The reply
One JSON object, no code fences. `files` maps each slide's file name to its full HTML;
`slides` lists a post's file names in order:

```json
{
  "week": "2026-11-16",
  "notes": "one line: the week's angle",
  "posts": [
    {
      "day": "2026-11-16", "time": "08:30",
      "slug": "streak-monday",
      "pillar": "humor | engagement | feature | badges | special-edition | community",
      "slides": ["mon-streak.html"],
      "caption": "Hook line first…\n\n…\n\nFree on the App Store · link in bio\n\n#FridgeCig #DietCoke #DietCokeAddict #fridgecigarette",
      "story_reshare": false
    }
  ],
  "files": {
    "mon-streak.html": "<!doctype html><html>…</html>"
  }
}
```
File names: letters, digits, `-`, `_`, ending in `.html`.

A post with 2–10 slides becomes a carousel. Times: when DC people reach for one,
about 08:00–09:00, 12:00–13:00 or 15:00.

## Rules (make_week.py enforces them; breaking one holds the week)
- One feed post on **every open day** (the prompt lists them; days with a post already
  in another queue file are not open).
- Variety: no pillar more than 3 times, at least 3 different pillars. Mix single images
  and at least one carousel. At least 2 posts show a **real app screen** (below).
- Captions: hook first, short, playful. Must contain `link in bio`. 4–6 hashtags,
  rotated from: #FridgeCig #DietCoke #DietCokeAddict #DCAddict #DietCokeTok
  #fridgecigarette #SodaTok #IndieApp
- `story_reshare: true` on 2–3 posts; they're reshared as a Story at 09:00 the next day.
- Don't repeat a headline or joke from the last two plans (read them).

## Voice
Read `screenshots/marketing/week/posting-calendar.md` and `screenshots/marketing/2.5.0-launch-copy.md`.
Self-aware Diet Coke devotion: "We don't judge. We just track." Funny, never mean,
never health claims, never anything implying Coca-Cola endorses us (it's an independent app).

## Facts (only these)
- Badges: titles and descriptions exactly as in `DietCokeTracker/Models/Badge.swift`.
- Drink types and special editions: `DietCokeTracker/Models/DrinkType.swift`.
- Features: what's visible in the captures below, the launch copy, and the recent commits listed in the prompt.
- No user numbers or download counts. No made-up people (screens show demo data; that's fine).

## Real app screens
Fresh simulator captures (1206×2622) are in `screenshots/marketing/captures/latest/`;
`index.json` there says what each shows (today, badges, cans, stats, history).
Read the image before using it, and make the headline match what's on screen.

## HTML slides
Each slide is a 1080×1350 page. Start from the examples in `screenshots/marketing/source/`
(`d2-friday-count.html`, `d3-badges.html`, `d6-quote.html`, `d8-rank-them.html`,
`example-screen.html`). From the weekly folder, paths are one level deeper:

```html
<!doctype html><html><head><meta charset=utf-8>
<link rel=stylesheet href=../../source/common.css><link rel=stylesheet href=../../source/social.css>
<link rel=stylesheet href=../../source/week.css><link rel=stylesheet href=../../source/screen.css>
<style>.headline{font-size:104px}</style></head><body><div class=bubbles></div>
<div class="tag">Monday</div>
<div class="headline">Protect the streak.</div>
<div class="phone-shot bleed" style="left:240px;top:470px;width:600px;height:900px"><img src="../../captures/latest/today.png"></div>
<script src=../../source/bubbles.js></script><script>fizz(80,1080,1350,4,42,[40,60,1040,1290]);</script></body></html>
```
- Brand footer: `<div class=brand><img src=../../source/icon.png><div><b>FridgeCig</b><span>Free on the App Store</span></div></div>` (skip it on slides with a phone bleeding off the bottom).
- Drink icons: `../../source/icons/*.svg`.
- Keep text big: headlines 90–150px, max ~7 words. Leave 60px margins.
- The phone and text must not overlap: put the phone below the headline.
- No external fonts, images or scripts. No emoji in headlines (they render inconsistently); emoji are fine in chips and captions.
