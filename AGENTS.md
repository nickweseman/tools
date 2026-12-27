# AGENTS.md

Small personal Windows utility scripts. Currently: PowerShell scripts that switch the Antigravity
desktop app between Google accounts and show the quota left on each one and on the Claude account.

## Status (as of 2026-12-27)

- Working. Public GitHub repo, default branch `master`. Nothing is deployed or hosted.
- Nick ran the switcher on his PC on 2026-12-21, after the account list moved to `accounts.txt`, and
  confirmed it works.
- The window also shows quota (added 2026-12-27). Antigravity figures were checked live for all three
  accounts. Nick confirmed on 2026-12-27 that the Claude section works in his own window; no agent has
  seen those figures. The real account switch was not reported on after this change (its script is
  unchanged; the button was tested with a stand-in script).
- No automated tests; the scripts are checked by parsing them and running them by hand.

## Where work picks up next

Nothing in progress.

## Layout

- `switch-agy-ui.ps1`: window with one button per account; calls `switch-agy.ps1`.
  Shows quota left per account, loaded on background threads.
- `quota.ps1`: quota readers, dot-sourced by the window. Antigravity: `agy-switch refresh` then
  `agy-switch quota`. Claude: `claude -p "/usage"`, which is answered locally and uses no quota.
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
- Quota readers must not read or store sign-in tokens; they only call `agy-switch` and Claude Code.
- Show missing or old quota figures as unavailable or old, never as current.
- A switch must wait for a running `agy-switch refresh` to finish.

## Environment

- `claude` is not on `PATH` (2026-12-27). `quota.ps1` falls back to the copy inside the Claude desktop
  app, whose folder name changes with each update.
- Claude Code needs its own sign-in; it can't use the desktop app's. It expires after about a month
  (the 2026-12-27 one ends between 2027-01-21 and 2027-01-24). When the Claude section says it isn't
  signed in, run this in PowerShell, finish in the browser, then reopen the switcher or click Refresh:
  `. C:\dev\tools\quota.ps1; & (Find-ClaudeExe) auth login`
- Agent sessions always see Claude Code as signed out, so only Nick can check the Claude figures.
- `claude -p "/usage"` is not documented by Anthropic, so its text may change. Don't test it from Git
  Bash without `MSYS_NO_PATHCONV=1`: Bash rewrites `/usage` as a file path.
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

- 2026-12-27: added quota to the switcher window at Nick's request.
  - Antigravity figures come from `agy-switch`, which already had quota commands. Its cache was empty, so
    each load runs `refresh` first. If that fails, cached figures are shown and labelled old.
  - Claude figures come from Claude Code's `/usage`. Reading its saved token directly was rejected: that
    is undocumented and would put a sign-in token in this script's hands. The reader accepts only
    "N% used" lines and shows it as percent left; anything else is shown as unavailable.
  - Tested by driving a scratch copy of the window: load, Refresh, and a switch clicked during a load.
- 2026-12-21: repo created from three existing scripts (first commit `b2a6563`).
  - Moved the hard-coded account emails out of `switch-agy-ui.ps1` into git-ignored `accounts.txt`,
    because the repo is public. The window shows a message and exits if the list is missing or empty.
    `capture-agy.ps1` and `switch-agy.ps1` were not changed.
  - Added `.gitattributes`, `.gitignore`, `accounts.example.txt`, `AGENTS.md`, and `CLAUDE.md`. No
    `SPEC.md`: there is no phased work to describe.
  - Created the GitHub repo through the GitHub API with the saved Git login, with Nick's approval for
    that one use. Ask again before using that login for anything beyond normal Git operations.
