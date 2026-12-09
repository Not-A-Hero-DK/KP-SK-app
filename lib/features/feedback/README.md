# In-app feedback receiver contract

This is the disabled-by-default client for issue #9. The About screen retains
its email option. Even a compiled app cannot submit with the default empty
`KP_FEEDBACK_ENDPOINT`; no host is configured by this change.

## Contract for a future receiver

A build whose owner has chosen and approved a receiver can opt in via
`--dart-define=KP_FEEDBACK_ENDPOINT=<approved HTTPS endpoint>`. Use a separate
origin from any hosted app so browser cookies are not included. Do not put
secrets, tokens or access information in the URL or compiled application.

After the user presses Send, the client performs one POST with JSON and
`Content-Type: application/json; charset=utf-8`. A successful receiver should
return **204 No Content only after** reliably storing the message or enqueueing
it with the private inbox. Return 429 for rate limiting, and do not redirect
or report acceptance for invalid submissions or failures.

```json
{
  "schema": 1,
  "message": "My free-text feedback",
  "diagnostics": { "platform": "android", "version": "1.0.0", "build": "6" }
}
```

The client never adds diagnostics unless the user selects the checkbox and
can see the values. The object and its version/build fields may be absent.
The platform is not an exact device model or OS version. No account data,
email, unique device ID, GPS location, persistent diagnostic token, or extra
permission is requested. The user can type their own details into the free
text, so display the existing warning and do not label this flow anonymous
until the receiving and hosting arrangements justify that promise.

## Release gate (not configured by this change)

- Choose a managed or self-hosted HTTPS receiver and an authenticated,
  private developer inbox, with staff access and transport/storage protections.
- Require the exact schema and supported fields, bound requests before JSON
  parsing, and reject blank messages or messages longer than 2,000 Unicode
  code points. Store and render submitted text only as plain text.
- Apply abuse protection server-side, including a bounded request rate/size
  and actionable operational alerting. Do not treat a compiled client secret
  or a claimed platform as authorization.
- Choose retention/deletion rules, minimize identifiers and access logs, and
  publish a plain-language data notice. On web, configure CORS only for the
  approved app origins, with no credentialed request support.
- Verify with a controlled receiver and private inbox: a no-sign-in message
  reaches the correct reader; the outgoing/request-stored fields match the
  disclosure; failures and rate limiting are honest; no diagnostic data is
  sent when declined or unavailable. Until that is done, leave the production
  variable unset and issue #9 open.

A timeout or disconnected response may occur after a server received the
message. The client does not retry automatically or claim success without
a 204. A user who chooses to retry may submit the same message twice.
