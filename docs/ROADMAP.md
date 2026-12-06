# Roadmap

Ideas for growing the app, gathered from the December 2026 feature audit. They
are not commitments. Remove each item when it ships.

## Architecture (agreed, before the app grows)

| # | Change | Why |
|---|---|---|
| 1 | Move storage from SharedPreferences to SQLite (drift) | Every change re-saves the whole transaction list as one JSON string; startup, saving and memory all grow with the data |
| 2 | Store only the category id in each transaction | The embedded copy caused stale-name bugs and makes a rename rewrite every entry |
| 3 | Replace singletons with injected repositories | Global state makes tests depend on shared state across the isolate |
| 4 | Split `CounterBloc` (transactions, filters/search, budgets) | One bloc does entries, filters, search, restore, migration and budget alerts |
| 5 | Store money as whole cents (`int`) | Rules out rounding drift in totals; input already works in cents |
| 6 | Delete markers alongside `editedAt` | Deletions survive a merge; groundwork for cloud sync |
| 7 | Heavy work off the UI thread | Charts, calendar and budget totals as database queries or in an isolate |

## Features with the best payoff

| Area | Ideas |
|---|---|
| Transactions | Recurring entries, multiple accounts (cash/card) with transfers, tags, split transactions, an undo snackbar on delete |
| Search and filters | Custom date ranges; filters by category, type or amount; saved filters |
| Categories | Subcategories, archiving instead of deleting, merging two categories, reordering, a preset colour palette |
| Budgets | Weekly or yearly periods, carrying unspent money over, an overall monthly budget, savings goals |
| Receipt scanning | Read the date and merchant (suggest a category), keep the receipt photo attached |
| Calendar and charts | Tap a day to add an entry already dated, a pie chart by category, month-over-month and yearly trends |
| Backup | A "Restore from backup" step in onboarding, Google Drive or iCloud sync, optional encryption |
| Reminders | A recurring daily "log your expenses" reminder, editing reminders |
| Home-screen widget | Today's or this month's totals instead of all-time, quick-add buttons |
| Privacy and settings | App lock (PIN or biometrics), a hide-balance toggle, "Delete all data", a manual light/dark switch |
