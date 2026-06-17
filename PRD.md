# Doodle A Day — Product Requirements Document

## Vision

A daily creativity habit app disguised as a spiral notebook. Not a pro drawing tool — just a gentle spark. Open it, see your prompt, draw something in 5 minutes, close it. Come back tomorrow.

---

## Core Concept

Like a 5-year gratitude journal, but for drawing. The same date every year shows the same prompt ("cat", "golden hour", "your mug"). You can look back and see how your style has grown year over year.

---

## Features (Shipped / In Progress)

### Opening Experience
- **Flip animation** — Realistic 3D notebook cover flips open on launch (rotation3DEffect, perspective, coil binding strip)
- **Onboarding** — 2-screen: welcome + prompts opt-in. User decides upfront whether they want daily prompts or free drawing.

### Canvas
- **Spiral notebook aesthetic** — Photorealistic coil binding with gradient rings, specular highlights, inner shadow. Page stack effect on right/bottom edge suggesting depth.
- **Paper texture** — Warm cream (#F7F0E2) base + deterministic grain overlay using LCG noise, multiply blend mode. Like actual paper.
- **Binding shadows** — Left and top edge shadows to simulate binding crease.
- **Square canvas** — Same proportions every day.

### Tools
- **Pen** — 3px, full opacity, smooth bezier curves
- **Pencil** — 1.8px, 70% opacity, lighter feel
- **Crayon** — 14px, 52% opacity, thick and painterly
- **Eraser** — 32px, draws in paper color
- **8-color palette** — Black, blue, red, orange, yellow, green, purple, pink
- **Undo** — Per stroke

### Daily Prompts
- 365 unique prompts, indexed by day-of-year (same prompt on same calendar date each year)
- Shown in a banner above the canvas
- Can be toggled off globally in settings / onboarding
- Examples: cat, stargazing, golden hour, autumn leaf, your mug, childhood memory

### Persistence
- Strokes saved as JSON to UserDefaults, keyed by date (yyyy-MM-dd)
- Auto-save on stroke completion
- Today's doodle loads on app open

---

## Planned Features

### Widget (In Progress)
- **Year-view widget** — Grid of 365 cells. Days with doodles show thumbnail. Empty days show a dot.
- Reference: like GitHub contribution graph but with actual drawings
- Sizes: small (streak counter), medium (month grid), large (year grid)
- Requires: Widget Extension target + App Group for shared storage

### Journal Cover Colors (IAP)
- Default: lavender/purple
- Unlockable cover colors: $0.99 each — forest green, warm red, ocean blue, midnight navy, blush pink, golden yellow
- Shown during the flip animation and in the widget background

### Paper Styles (IAP)
- Default: plain warm cream paper
- Unlockable at $0.99: dotted grid, ruled lines, graph/square grid, blank white
- Setting persists per user (not per day)
- Applied as a Canvas overlay layer beneath strokes — dots/lines drawn at low opacity so they show through drawings but don't compete

### Share Screen (Planned)
- Dedicated share view showing today's doodle in the notebook frame (coil + paper)
- Options: save to Photos, share to Instagram Stories (sized 9:16 with notebook centered), copy image
- Prompt shown as caption text below the doodle
- "Day N of 365" counter shown on the share card

### Archive / Page Flip View
- Browse past doodles with a swipe/page-flip gesture
- "This day last year" view to compare
- Same prompt appears at top for historical days

### Settings
- Toggle prompts on/off
- Change journal cover color (links to IAP)
- Notification: daily reminder at custom time ("Time to doodle!")

### Streak & Motivation
- Streak counter ("12 days in a row!")
- Shown in widget and on main screen
- No guilt mechanic — missing a day doesn't reset, just shows a gap

---

## Paper App Inspirations

Paper app is the gold standard for digital journaling feel. Things worth borrowing for Doodle A Day:

| Feature | Paper | Doodle A Day adaptation |
|---|---|---|
| Smooth ink feel | Bezier curve smoothing | ✅ Already implemented |
| Minimal UI | Toolbar hides during drawing | Consider fading toolbar slightly |
| Page flip | Swipe between pages | Planned for archive view |
| Rewind | Animated undo showing strokes reversing | Could replace plain undo |
| Watercolor wash | Large soft semi-transparent blobs | Add as 5th tool "wash" |
| Speed-sensitive width | Line thins at high velocity | Nice upgrade for pen/pencil |
| Smart cover | Cover IS the personality | ✅ Notebook flip + cover colors IAP |
| Zoom | Pinch to zoom into canvas detail | Useful for detail work |

**What NOT to copy:** color mixing, layers, shape tools — this isn't meant to be a pro app.

---

## Technical Architecture

```
doodleaday/
├── ContentView.swift       — All views: root, onboarding, splash, canvas, toolbar
├── doodleadayApp.swift     — App entry point (no SwiftData needed)
├── DoodleWidget.swift      — Widget extension (separate Xcode target required)
└── Assets.xcassets/

Data layer:
- UserDefaults: strokes as JSON, keyed "doodle_2026-06-01"
- App Group (future): rendered PNGs for widget access
```

### Adding the Widget Target
1. Xcode → File → New → Target → Widget Extension
2. Name: "DoodleWidget"
3. Add App Group capability to both targets: `group.com.yourname.doodleaday`
4. Update DoodleStore to write to App Group container

---

## Non-Goals

- Not a full Procreate / Procreate Pocket replacement
- No layers, blend modes, shape tools, text tools
- No cloud sync (local-first; iCloud backup via UserDefaults sync is fine)
- No social feed / following

---

## Success Metrics

- D7 retention (users who draw on day 7 after install)
- Streak distribution (% of users at 7, 30, 100 days)
- IAP conversion rate on cover colors
- Widget installs

---

_Last updated: June 2026_
