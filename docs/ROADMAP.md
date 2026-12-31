# Roadmap

Ideas for growing the app, gathered from the December 2026 feature audit. They
are not commitments. Remove each item when it ships.

## Architecture (agreed, before the app grows)

| # | Change | Why |
|---|---|---|
| 1 | Delete the frozen SharedPreferences JSON copy, one release after the SQLite migration | It is kept only as a recovery net for the upgrade |

## Features with the best payoff

| Area | Ideas |
|---|---|
| Transactions | Multiple accounts (cash/card) with transfers, tags, split transactions |
| Budgets | Weekly or yearly periods, carrying unspent money over, savings goals |
| Receipt scanning | Read the date and merchant (suggest a category), include photos in backups, a better reader than Tesseract (PP-OCRv5 was tried, see `.claude/docs/receipts.md`) |
| Calendar and charts | Tap a day to add an entry already dated, yearly trends |
| Reminders | Editing reminders |
| Privacy and settings | "Delete all data" |
