# Roadmap

Ideas for growing the app, gathered from the December 2026 feature audit. They
are not commitments. Remove each item when it ships.

## Architecture (agreed, before the app grows)

| # | Change | Why |
|---|---|---|
| 1 | Drop the embedded category from `IncomeExpense` | The database already stores only the id; the in-memory copy still has to be kept in sync on every rename |
| 2 | Replace singletons with injected repositories | Global state makes tests depend on shared state across the isolate |
| 3 | Split `CounterBloc` (transactions, filters/search, budgets) | One bloc does entries, filters, search, restore, migration and budget alerts |
| 4 | Store money as whole cents (`int`) | Rules out rounding drift in totals; input already works in cents |
| 5 | Delete markers alongside `editedAt` | Deletions survive a merge; groundwork for cloud sync |
| 6 | Heavy work off the UI thread | Charts, calendar and budget totals as SQL queries (indexes on date and category exist) |
| 7 | Delete the frozen SharedPreferences JSON copy, one release after the SQLite migration | It is kept only as a recovery net for the upgrade |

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
