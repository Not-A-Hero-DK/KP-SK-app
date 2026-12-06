# Device calendar export

The programme exports published, scheduled sessions, not unscheduled proposals
or My KP account data. The activity's **Add to calendar** button opens the
device's calendar editor with the title, time, venue and description filled in.
If the activity repeats, choose the published date, time and room first. Nothing
is saved until the user saves in the editor. Android and iOS 17+ do not request
app-wide calendar access for the editor; iOS 16 and earlier may request access.
No Google API, Google sign-in or KP server-side calendar endpoint is used.

**Settings → Export entire programme** confirms the scheduled session count
before requesting calendar access. Android lists visible writable calendars
using their names and account labels, never their existing events, and writes
the batch only to the calendar the user chooses. iOS 17+ requests write-only
access and uses the user's default calendar. Older iOS versions use the legacy
calendar authorization prompt. Calendar names and contents are not uploaded.
A successful export is a one-time copy, not a subscription. Exporting a second
time can duplicate entries; changes to the programme do not update previously
exported sessions.

The browser downloads a standard .ics file. The native share sheet offers that
same file if calendar access is denied, no native calendar is available, or
the user prefers a file. Which apps can import it varies by device. The file
contains UTC start/end times, a stable UID per unchanged session, and safely
escaped text. Existing calendar records are not queried for duplicates.
A native write failure that might already have inserted some events is
reported without automatically re-offering a file containing all sessions.

## Manual release checks

Use a test calendar, not a live personal or shared calendar. On Android check
add/cancel for one event, choosing a calendar for a small published programme,
declining bulk permission, and sharing the fallback file. On iOS check the
native event editor and the write-only prompt/default-calendar destination.
Check an event against programme time after changing the phone's time zone.
Then verify Settings reports no scheduled sessions when the feed is empty.
