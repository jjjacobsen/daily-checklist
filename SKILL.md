---
name: daily-checklist
description: Prepares tomorrow's daily note in Obsidian deterministically with recurring tasks, open loops, unchecked carryover, a non-repeating principle, and a fixed KJV verse. Can run at any time and be rerun safely. Configure automated run times in the scheduler
compatibility: Requires Ruby. Defaults to ~/Obsidian/Personal
---

# Daily Checklist

## Situation

Obsidian has a core plugin called "Daily notes". Daily notes live in `~/Obsidian/Personal/daily` as `YYYY-MM-DD.md`, with `daily-template.md` in the same directory. The vault also contains `backlog.md` (with `## Open Loops`), `recurring.md`, and `principles.md`. `scripts/prepare.rb` populates every section without external services or AI-generated content.

## Instructions

1. Run the deterministic script from this skill's directory. It writes tomorrow's note and prints its path. No further steps are needed.

   ```bash
   mise exec -- ruby scripts/prepare.rb
   ```

   Pass a vault directory as the first argument to override `~/Obsidian/Personal`. Current dates use `America/Chicago`. If the user provides a date to treat as today, set `DAILY_CHECKLIST_TODAY` for the command. Tomorrow is always the following day.

   ```bash
   mise exec -- ruby scripts/prepare.rb /path/to/vault
   DAILY_CHECKLIST_TODAY=YYYY-MM-DD mise exec -- ruby scripts/prepare.rb
   ```

2. The script handles these rules automatically:

   - **Checklist**: combines recurring tasks due on or before tomorrow, top-level items from `## Open Loops` in `backlog.md` (skipping `- [x]` and `- [X]`), and unchecked `- [ ]` items from today's `## Checklist`. It deduplicates by task text (ignoring wiki link markup) against both checked and unchecked items already in tomorrow's checklist
   - **Existing tomorrow**: if tomorrow's note already exists, it updates it in place. Existing checklist items (including completed ones), Notes, Principle (once non-empty), and all other content are preserved. Missing items are appended and `## Daily Verse` is set to the fixed passage
   - **Wiki links**: tomorrow's items keep their Obsidian links. Only today's unchecked checklist items have links removed in today's note (`[[target]]` becomes `target`, `[[target|display]]` becomes `display`). Checked items and other sections in today's note are untouched
   - **Recurring table**: `recurring.md` needs `Task`, `Next Due`, and `Interval` columns. An optional fourth `Mode` column defaults to `fixed` when missing or blank. Fixed tasks use existing rules: when due, add them and advance `Next Due` by `Interval` until after tomorrow (`1d`, `2w`, `3mo`, `1y`, or weekdays such as `Mon,Wed,Fri`), or remove the row when `Interval` is `-`. Completion tasks (`Mode` = `completion`) stay due in the table until their matching checklist item is checked in a daily note; the next run that treats that note as today sets `Next Due` from that note's date plus `Interval`. `Interval` `-` rows are one-time in either mode
   - **Scheduled only**: `Mode` = `scheduled` keeps a fixed repeating schedule, skips missed dates and leaves unchecked items on their original day. For example, a missed Friday gym session does not appear on Saturday
   - **Notes**: keeps the template's or existing note's `## Notes` content and adds an empty `## Notes` heading if missing
   - **Principle**: if the section is empty, picks a random top-level bullet from `principles.md` (any section) with its indented sub-bullets, excluding top-level bullets used in `## Principle` in the seven daily notes before tomorrow. A populated Principle section is left unchanged on reruns
   - **Daily Verse**: always sets this exact passage:

     > Teach me thy way, O LORD; I will walk in thy truth: unite my heart to fear thy name.
     >
     > I will praise thee, O Lord my God, with all my heart: and I will glorify thy name for evermore.

     Psalm 86:11–12 (KJV)

   - **Spacing**: ensures exactly two blank lines before each H2 heading after the first
