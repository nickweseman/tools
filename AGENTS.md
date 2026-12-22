# AGENTS.md

Small personal Windows utility scripts. Currently: PowerShell scripts that switch the Antigravity
desktop app between Google accounts.

## Status (as of 2026-12-21)

- Repo created from existing working scripts. No automated tests.
- The UI's account list was moved out of `switch-agy-ui.ps1` into git-ignored `accounts.txt` so no
  emails are committed. Checked by script parse and list loading only; the window and an actual
  account switch were not run after the change.

## Where work picks up next

Nothing in progress.

## Layout

- `switch-agy-ui.ps1`: window with one button per account; calls `switch-agy.ps1`.
- `switch-agy.ps1 <email>`: closes Antigravity, swaps its stored credential, relaunches it.
  Requires AntiGravity Switch at `%LOCALAPPDATA%\agy-switch\agy-switch.exe`.
- `capture-agy.ps1 <email>`: after a manual login, saves that account's credential so later switches
  can restore it.
- `accounts.txt` (git-ignored): one email per line, in button order. Copy `accounts.example.txt`.

## Rules (do not regress)

- Public repo: never commit account emails, tokens, or credentials. Credentials stay in Windows
  Credential Manager; account emails stay in `accounts.txt`.
- `switch-agy.ps1` must close Antigravity before touching credentials, or the app can write its
  current account back.
- Never overwrite a captured credential with a transformed legacy token.

## Environment

- Windows PowerShell 5.1.

## Decided: do not raise again

None yet.

## History

- 2026-12-21: repo created.
