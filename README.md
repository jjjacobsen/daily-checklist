# daily-checklist

Deterministic Ruby script that prepares tomorrow's daily note in an Obsidian vault. It populates `## Checklist`, `## Notes`, `## Principle`, and `## Daily Verse` in one run and can be rerun safely without duplicating items or overwriting existing content and completed items.

Usage (from the repository or skill directory):

```bash
mise exec -- ruby scripts/prepare.rb [vault-dir]
```

- Default vault: `~/Obsidian/Personal`
- Date timezone: `America/Chicago`
- Override the date treated as today when preparing a missed checklist (prepares the following day):

  ```bash
  DAILY_CHECKLIST_TODAY=2025-03-10 mise exec -- ruby scripts/prepare.rb
  ```

This prepares the note for `2025-03-11`.

## Behavior

- Checklist combines due rows from `recurring.md`, unchecked/plain top-level items under `## Open Loops` in `backlog.md`, and today's unchecked checklist items. Duplicates (including completed items already in tomorrow) are skipped
- Today's unchecked items are delinked in today's note only. Their wiki links are kept on the carried items in tomorrow's note
- `recurring.md` supports an optional `Mode` column. Blank or missing `Mode` is `fixed`: due tasks advance by `Interval` (`1d`, `2w`, `3mo`, `1y`, or `Mon,Wed,Fri`) or are removed for one-time `-`. `completion` waits until the task is checked in a daily note, then schedules `Next Due` from that note's date plus `Interval`
- `scheduled` follows the fixed calendar but skips missed dates and never carries unchecked items forward. Use it for repeating tasks such as Gym on `Mon,Wed,Fri`
- Principle is a random top-level bullet with its children from `principles.md`, avoiding principles used in the previous seven days of daily notes. Once populated in tomorrow's note, it stays unchanged
- Daily Verse is always Psalm 86:11–12 (KJV). Notes content is preserved, and an empty `## Notes` section is added if missing
