# Hush - Your menu bar. Your choice.

Hush hides the macOS 27.3 menu bar badge for System & App Protection Override.

The badge appears while one app is controlling another. System Settings can turn off the Live Activity for each app, and the badge still stays in the menu bar. The old Terminal feature-flag switch for that badge no longer takes effect. Hush keeps the badge out of the menu bar, hides its status item, and turns the indicator’s Live Activity off.

Apps keep the access you already gave them. Hush does not remove those permissions, and it does not turn off System Integrity Protection.

## What it changes

Hide does three things, then restarts Menu Bar Agent. The menu bar blinks once.

- Control Center’s menu bar list gets one record for `com.apple.accessibility.AXVisualSupportAgent`, marked not allowed. Every other app’s record stays as it was.
- The indicator’s status item is hidden for this Mac and for the whole account.
- The indicator’s Live Activity authorization is turned off.

If the badge is already sitting in the bar, hold Command and drag it off. Control Center then leaves it off.

Show removes that Control Center record, deletes the hidden-status settings, and turns the Live Activity authorization back to the macOS default. The badge can appear again the next time an app uses System & App Protection Override.

Before Hush rewrites the Control Center list, it saves a copy under `~/Library/Application Support/Hush/backups/`. A change that leaves the list as it already is does not write a new copy.

## Full Disk Access

macOS blocks a normal launch of Hush from writing Control Center’s preferences. Starting that write from Terminal, or with an administrator password, is blocked too. The window then says so and can open the Full Disk Access pane.

1. Open System Settings → Privacy & Security → Full Disk Access.
2. Turn Hush on. If it is not in the list, click +, then choose `Hush.app`.
3. Quit Hush and open it again. macOS only notices the new access the next time Hush launches.
4. Click **Hide the badge** or **Show the badge**.

`Hush hide` and `Hush restore` from a Terminal that is already allowed to write that file do not need Full Disk Access for the Hush window.

## Use

```
Hush status
Hush hide
Hush restore
```

`status` prints the macOS version, whether the menu bar record is kept out, whether the status items are hidden, whether the Live Activity is off, the old feature flag, and whether the indicator process is running. The old feature flag can read as off. macOS 27.3 no longer honors it.

## Build

```
./build-app.sh
```

The script uses Xcode’s Swift, runs `--self-test`, and builds `Hush.app`. `./build-app.sh --no-launch` skips opening the app. The window stays 440×400 and does not restore an old saved frame.
