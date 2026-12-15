# YourSavings implementation plan

## Phase 1 — Project inspection and planning (complete)

- The repository was a stock Flutter counter app with one demo dependency and no finance, calendar, health, journal, notification, or data layer.
- The project targets Flutter 3.50.1 / Dart 3.14.0. The local Flutter SDK is installed at `C:\Users\DELL\Develop\flutter` but is not on the shell PATH.
- The app will remain offline-first. SQLite is the system of record; menstrual and journal records will not be sent to a server. Gold and silver prices are the only planned online feature.
- Architecture: feature-oriented Flutter presentation, small repositories over a versioned SQLite database, a settings repository, and dedicated local notification and market-price services in later phases.

## Phase 2 — Core foundation (complete)

- Replace the counter screen with the five-section navigation shell.
- Add a versioned SQLite schema for finance, budgets, events, tasks, cycle entries, journal entries, settings, and cached metal prices.
- Encrypt the database with SQLCipher and keep its generated key in the operating system's secure storage.
- Persist theme and optional device-authentication lock settings locally.
- Add the three theme foundations and establish the app's shared visual language.

## Phase 3 — Finance and dashboard

**Complete**

- Implement categories, income and expense CRUD, filters, reporting totals, budget periods, and useful charts.
- Track starting and current balances across multiple bank, e-wallet (including eSewa and Khalti), cash, and other accounts; attach income and expenses to an account. Salary is available as an income category.
- Put the global add income/expense action in the center of the bottom navigation.
- Add calculation, category, budget, and persistence tests.
- Dashboard shows balances, daily/weekly/monthly spend, category breakdown, income-versus-expense comparison, recent transactions, and remaining budget progress.

## Phase 4 — Calendar, cycle tracking, and journal

**Complete**

- Implement event/task CRUD, recurrence, priorities, reminders, completion, and monthly/weekly calendar views.
- Implement editable cycle history, period duration/symptoms/notes, cautious estimates, and calendar indicators.
- Implement private journal CRUD, date/time, mood/tags, search, date browsing, and filters.
- Keep all health and journal content in the encrypted on-device database.

## Phase 5 — Local notifications and optional market prices

**Complete**

- Schedule and cancel device-local reminders for budget thresholds, events, tasks, and user-selected cycle estimates; use generic notification text.
- Add optional manually refreshed Nepal precious-metal prices from the Nepal Gold and Silver Dealers Association public page. Cache successful responses locally and label source/time; show previous-price comparisons only after observing a change.

## Phase 6 — Quality and release refinement

**Remaining**

- Complete device-level notification, lock, migration, and permission checks on Android/iOS.
- Add local export/import, then review accessibility, offline behavior, and backup/data-loss limits.

## Privacy and market-data limits

- SQLite is encrypted with SQLCipher using a key stored in OS secure storage. Cycle and journal data do not use network services.
- App lock uses device authentication; a PIN option is not implemented.
- Local export/import is still pending in Phase 6. Android cloud backup is disabled.
- The metal-price service reads the association's public HTML page because no documented API or previous-day value was found. A changed rate is compared only with a previously observed on-device rate; a page-layout change fails safely and leaves cached values visible.
- Notifications use the device's local timezone and generic content so sensitive cycle details are not shown on the lock screen.
