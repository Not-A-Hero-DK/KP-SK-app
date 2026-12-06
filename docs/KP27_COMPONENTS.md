# Knudepunkt 27 component reference

Open [the Knudepunkt Stitch project](https://stitch.google.com/projects/324282800166444774) and find **Knudepunkt · Component Library**. The design board is a visual reference, not a Flutter widget library. For implementation, start with the actual widgets below and the semantic theme in [edition.dart](../lib/app/edition.dart).

## Foundations

The brand palette is navy `#000D2A`, blue `#256292`, muted blue `#698CA7`, red accent `#FF0000`, black and white. Display text uses Exo 2; body and labels use Montserrat. Keep starfield artwork behind readable surfaces. Use labels or icons as well as colour to indicate selection, errors and status.

### Primary actions

| State | Light and dark themes |
| --- | --- |
| Default | White label and icon on `#CC0000` (~5.89:1 for white text) |
| Hover (pointer) | White on `#BD0000` |
| Pressed | White on `#A80000`; pressed wins over hover |
| Keyboard focus | 3 px outline, `#256292` in light theme and `#7BB3E0` in dark theme |
| Disabled / busy | Neutral disabled surface; use a progress indicator and label when waiting |

Bright `#FF0000` stays an accent; white on it measures ~4.00:1 and does not meet the [WCAG minimum for regular text](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html). Secondary actions use outline or text styles rather than red. Keep a minimum 48 logical pixels for primary touch targets.

### Programme area and format

- Show the written area name on an opaque badge immediately before the favourite column. Align badge ends across rows. The [official areas](https://knudepunkt27.dk/program-events/) use the same fills in both normal themes: Recreational #DDCCE2, Operation #F3B0B0, Engineering #C7E9C5, Navigation #F5EAC1, Research #C0D8E9, all with #000D2A text. The timetable uses the same badges.
- In normal list rows the format is a glyph under the time, with an accessible text label/tooltip. Miscellaneous uses the same bundled sparkle as the detail view, not an ellipsis or the favourite icon.
- In colour-blind mode keep written area names on neutral badges and show the format as a single icon-and-name badge. Set it under the time when there is room, or on its own line on narrow or large-text rows so the label does not squeeze the title. Filters and activity detail keep their written format names.

## Where components live

| Family | Implementation reference | States to review |
| --- | --- | --- |
| Buttons, links, icon actions | [Shared theme](../lib/app/edition.dart), [copy and external links](../lib/features/info/guide_topics.dart) | Default, pointer hover, focus, pressed, disabled; loading where applicable |
| Search, login, validation | [Guide header](../lib/features/info/guide_components.dart), [My KP](../lib/features/account/my_kp_screen.dart) | Empty, filled, focused, validation error, signing in, unavailable, signed in |
| Filters, chips, agenda, ratings, timetable | [Programme](../lib/features/programme/programme_screen.dart) | Filter count, selected chips, no matches, loading/offline/unpublished, saved and conflicted, layout menu open |
| App navigation, hero, cards, lists | [App shell](../lib/app/conference_app.dart), [Today](../lib/features/today/today_screen.dart), [Info](../lib/features/info/information_screen.dart) | Selected tab, scroll, long labels, external destinations, safety and contact groups |
| Appearance, language, and accessibility | [Settings](../lib/features/settings/settings_screen.dart) | Light, dark, system; switch on/off; phone or explicit language; dropdown open; large type |
| Dialogs, exports, offline readiness | [Update dialog](../lib/app/conference_upgrade_alert.dart), [calendar](../lib/features/calendar/calendar_export.dart), [offline](../lib/features/info/offline_status_screen.dart) | Cancel/confirm, chooser, denial and file fallback, refresh/loading, retry, offline/ready |
| Maps, reader, contact sharing | [Venue maps](../lib/features/venue/venue_maps_screen.dart), [Book](../lib/features/book/book_screen.dart), [contact QR](../lib/features/contacts/contact_share_screen.dart) | Available/unavailable, zoom and rotate, reader appearance/progress, pick/share/scan |

Review both themes, colour-blind mode and narrow layouts with larger text. Keep superseded mockups in **Outdated** instead of treating them as current references.
