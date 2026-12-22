# AGENTS.md

Small personal Windows utility scripts. Currently: PowerShell scripts that switch the Antigravity
desktop app between Google accounts.

## Status (as of 2026-12-21)

- Working. Public GitHub repo, default branch `master`. Nothing is deployed or hosted.
- Nick ran the switcher on his PC on 2026-12-21, after the account list moved to `accounts.txt`, and
  confirmed it works.
- No automated tests; the scripts are checked by parsing them and running them by hand.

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

- Windows PowerShell 5.1. Run the UI with
  `powershell -ExecutionPolicy Bypass -File .\switch-agy-ui.ps1`.
- GitHub CLI (`gh`) was not installed as of 2026-12-21. Plain `git push` works through Git Credential
  Manager.

## Decided: do not raise again

- Sharing one Cloudflare connector login across Antigravity accounts: declined 2026-12-21. Antigravity
  stores that login per account, and it lasts about 30 days (per Cloudflare's public server code), so
  Nick will sign in once a month on each account. Do not add API-token or credential-copying
  workarounds to the switcher.

## History

- 2026-12-21: repo created from three existing scripts (first commit `b2a6563`).
  - Moved the hard-coded account emails out of `switch-agy-ui.ps1` into git-ignored `accounts.txt`,
    because the repo is public. The window shows a message and exits if the list is missing or empty.
    `capture-agy.ps1` and `switch-agy.ps1` were not changed.
  - Added `.gitattributes`, `.gitignore`, `accounts.example.txt`, `AGENTS.md`, and `CLAUDE.md`. No
    `SPEC.md`: there is no phased work to describe.
  - Created the GitHub repo through the GitHub API with the saved Git login, with Nick's approval for
    that one use. Ask again before using that login for anything beyond normal Git operations.
