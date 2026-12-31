# AGENTS.md

Small personal Windows utility scripts. Currently: PowerShell scripts that switch the Antigravity
desktop app between Google accounts and show the quota left on each one and on the Claude account.

## Status (as of 2026-12-31)

- Public GitHub repo, default branch `master`. Nothing is deployed or hosted.
- **Switching ended signed out in Antigravity 2.43.1 on 2026-12-31**, with the script before and after that
  day's fix. Probably caused by an agent's test, not by either script. See "Where work picks up next".
- Capture and re-save now accept only credentials Antigravity wrote itself (added 2026-12-31).
- Nick ran the switcher on his PC on 2026-12-21, after the account list moved to `accounts.txt`, and
  confirmed it works.
- The window also shows quota (added 2026-12-27). Antigravity figures were checked live for all three
  accounts. Nick confirmed on 2026-12-27 that the Claude section works in his own window; no agent has
  seen those figures. The real account switch was not reported on after this change (its script is
  unchanged; the button was tested with a stand-in script).
- No automated tests; the scripts are checked by parsing them and running them by hand.

## Where work picks up next

Waiting for Nick to sign in to Antigravity once (Continue with Google) and run `capture-agy.ps1`. Then retest
a round trip between two accounts (acceptance A4 of the 2026-12-31 task). `switch-agy.ps1` was not changed
for this.

- Antigravity has two sign-in modes: unified (`gemini:antigravity-unified`) and legacy (`gemini:antigravity`).
- At 14:34:55 on 2026-12-31 an agent's test launched the app with a deliberately expired transformed
  credential. The app was in unified mode, rejected it and signed out. Every later launch used the legacy
  slot, where `agy-switch`'s token lacks the `aicode` scope, so the app signed out again and emptied that slot.
- Likely cause (not confirmed): that sign-out cleared the app's memory of the last login type. Its binary has
  a `recordSavedHint` function in the unified login code. Launch options and app version did not change. If a
  real login does not fix switching, this theory is wrong; look again.
- If a legacy slot is emptied, `agy` loses its login. Restore it without touching the app:
  `agy-switch switch <email> --target agy`.

Also open: a fresh "Continue with Google" login followed by `capture-agy.ps1` has not been run since the fix.
It was tested with the credential from a real login made earlier on 2026-12-31.

## Layout

- `switch-agy-ui.ps1`: window with one button per account; calls `switch-agy.ps1`.
  Shows quota left per account, loaded on background threads.
- `quota.ps1`: quota readers, dot-sourced by the window. Antigravity: `agy-switch refresh` then
  `agy-switch quota`. Claude: `claude -p "/usage"`, which is answered locally and uses no quota.
- `credential-check.ps1`: decides whether a credential is genuine; dot-sourced by the two scripts below. Its
  header holds the findings and the check's limits.
- `switch-agy.ps1 <email>`: closes Antigravity, swaps its stored credential, relaunches it.
  Requires AntiGravity Switch at `%LOCALAPPDATA%\agy-switch\agy-switch.exe`.
- `capture-agy.ps1 <email>`: after a manual login, saves that account's credential so later switches
  can restore it. Refuses, saving nothing, unless the credential is verified genuine.
- `accounts.txt` (git-ignored): one email per line, in button order. Copy `accounts.example.txt`.

## Rules (do not regress)

- Public repo: never commit account emails, tokens, or credentials. Credentials stay in Windows
  Credential Manager; account emails stay in `accounts.txt`.
- `switch-agy.ps1` must close Antigravity before touching credentials, or the app can write its
  current account back.
- Never save or overwrite a capture unless `Get-CredentialOrigin` returns `genuine`, and never print
  "genuine" otherwise.
- Never put the genuine (unified) token in the legacy slot. Tried 2026-12-31: `agy` then fails with "Client is
  not eligible for Gemini Code Assist for individuals". The legacy slot must hold `agy-switch`'s token.
- Don't launch Antigravity with an expired or invalid credential as a test; it changes how later launches sign in.
- When testing credentials, never print token values, including in errors. Don't name a PowerShell helper `H`
  or any other built-in alias: the alias runs instead, and its error prints the arguments (2026-12-31).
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

- 2026-12-31: `capture-agy.ps1` called every credential genuine, including the temporary one `switch-agy.ps1`
  builds when no capture exists. The outgoing re-save in `switch-agy.ps1` had the same hole.
  - Genuine credentials have `writer_id` and no `id_token`; transformed ones have no `writer_id` and an
    `id_token` issued to `agy-switch`'s OAuth client. The blob is enough, so no provenance marker was added.
  - Reproduced with the old script, then tested the new one: transformed (with and without an existing
    capture), unverified, wrong email, missing and genuine credentials. Switching away from a transformed
    credential left that account's capture unchanged by hash.
  - An expired transformed credential gave `unauthorized_client`; the app signed out and did not rewrite it.
  - All captures matched their starting hashes afterwards.
  - The maker_checker repo's `runner/accounts.py` (`switch_agy_headless`) has the same unchecked re-save. Not
    changed here.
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
