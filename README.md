# YourSavings

YourSavings is an offline-first personal finance and wellbeing app for Android and iOS. Personal records are stored on-device in an encrypted SQLite database; cycle and journal data are not sent to a server. The database key is kept in the operating system's secure storage.

## Build phases

See [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md) for the phased delivery plan and current progress. Phases 1–5 provide the local finance, calendar, cycle, journal, reminder, theme, lock, and optional market-price features. Local export/import and device-level release checks remain in Phase 6.

## Development

Finance tracking supports multiple cash, bank, and e-wallet accounts, including eSewa and Khalti. Opening balances are tracked alongside income and expenses assigned to each account. The global add action sits in the center of the bottom navigation, and Salary is available as an income category.

Use the Flutter SDK version specified by `pubspec.yaml` (`^3.14.0` Dart, Flutter 3.47 or newer). On this machine, Flutter is installed at `C:\Users\DELL\Develop\flutter\bin\flutter.bat`.

```powershell
flutter pub get
flutter analyze
flutter test
```

The encrypted database targets Android and iOS. Tests use SQLite FFI to exercise the schema and repositories without a device. Android release builds keep SQLCipher native classes during shrinking. Android app backup is disabled; export/import remains planned before release.
