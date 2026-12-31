# App lock and hidden amounts

## App lock
- Asks for the **phone's own screen lock** (`DeviceAuth`, `local_auth`):
  fingerprint or face, else PIN, pattern or password. The app stores no
  secret, and there is no app PIN to forget.
- `AppLockCubit` decides: locked at launch, and on return after more than a
  minute away (`grace`), so the camera, a file picker or Google sign-in don't
  lock it. Turning the lock on or off needs the screen lock too.
- `AppLockGate` sits in `MaterialApp.builder`, over the navigator. What was
  open stays as it was, and a widget's quick-add dialog waits behind the lock.
- **The cubit is built before `MaterialApp` on purpose**: observers hear the
  back button in order of registration, and it must come first or back would
  close screens behind the lock.
- Older Androids ask for the PIN on a screen of their own, so the app pauses
  and resumes around the prompt. `_askOnReturn` keeps a canceled prompt from
  coming straight back.
- A phone whose screen lock was **removed** opens without asking. Removing it
  took the PIN, and the alternative is losing access to the data.
- It hides the screen; it does not encrypt the database or the backups
  (backups have their own password).

## Android and iOS
- `MainActivity` must stay a `FlutterFragmentActivity` with AppCompat themes:
  the system prompt needs both. A fragment activity ignores
  `getFlutterShellArgs()`, so the Skia switch travels in the intent.
- Recent apps: `setRecentsScreenshotEnabled` from Android 13; before that
  `FLAG_SECURE`, which also blocks screenshots while the lock is on. On iOS
  the gate covers the app whenever it is not in front.

## Hidden amounts
- `HideAmountsCubit`: the eye on the main page, and a switch in Settings.
- **In a widget, write an amount with `context.watchAmountText()`**, never
  `formatAmount` directly; outside the tree, `amountTextFor`. Covers the app,
  the home-screen widgets and budget alerts.
- Still shown: the amount in a form being edited, and the amounts typed into a
  filter. Percentages and the shape of charts stay as well.
