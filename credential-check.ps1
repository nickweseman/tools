# Tells a credential Antigravity wrote itself from the temporary one switch-agy.ps1 builds out of
# agy-switch's legacy credential. Dot-sourced by capture-agy.ps1 and switch-agy.ps1.
#
# Why it matters: a transformed credential's tokens were issued to agy-switch's OAuth client. Antigravity
# can use them until the access token expires (up to about an hour), then its refresh is rejected with
# "unauthorized_client" and it signs out. Saved as a capture, it breaks every later switch to that account.
#
# Findings (2026-12-31, four genuine captures against a transformed credential):
#   genuine:     has writer_id (the name is in Antigravity's language_server.exe, not in agy-switch); no id_token
#   transformed: no writer_id; has an id_token whose aud/azp is agy-switch's OAuth client
# Both have the same token subfields. A genuine credential has no id_token, so its own client can't be read.
#
# Limits: this checks which program wrote the credential, not whether Google still accepts it. If Antigravity
# ever rewrote a transformed credential in its own format, it would pass. That was not seen while one was
# in use or after its token expired: Antigravity left it unchanged. If an update changes the format,
# the result is 'unverified' or 'transformed', so captures are refused rather than wrongly accepted.

# Takes the parsed gemini:antigravity-unified JSON. Returns 'genuine', 'transformed' or 'unverified'.
function Get-CredentialOrigin($json) {
  if (-not $json.writer_id) { return 'transformed' }
  if ($json.id_token) { return 'unverified' }
  return 'genuine'
}
