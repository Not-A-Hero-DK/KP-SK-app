# Stitch screen coverage

The latest `google stitch screens` exports are the visual reference. The Flutter app renders shared components with real data rather than loading the exported HTML. There are 44 variants; a variant can be a loading, narrow-screen, or dark state of the same route rather than a separate screen.

| Exports | Flutter counterpart and status |
| --- | --- |
| `today_before_event`, `today_during_event`, `today_dark_theme` | Editorial header, primary programme action and single official event card; live day number, actual next favourite and running sessions. Notices are not fabricated. |
| `programme_full_list`, `programme_agenda_events`, `programme_room_by_time`, `programme_filter_sheet`, `programme_dark_theme`, `programme_light_colour_blind_on`, `programme_narrow_large_text` | Programme shell, search, filters, date/room/time layouts and themes share the same live rows, with Source Code Pro for session times. |
| `programme_loading`, `programme_no_items`, `programme_before_times`, `programme_no_results`, `programme_failed_refresh` | Distinct real loading, empty, publication, filter and refresh states. |
| `programme_detail`, `programme_detail_no_times`, `programme_detail_registration`, `programme_changes_reg_states` | Detail, save control, time/room and no-times states. Registration controls, waitlist and change badges require an authoritative backend contract. |
| `my_schedule_empty`, `my_schedule_overlap_conflict` | Device-local favourites, grouped dates and real time overlaps; independent of My KP registrations. |
| `my_kp_signed_out_sign_in`, `my_kp_signing_in`, `my_kp_connection_error`, `my_kp_incorrect_credentials`, `my_kp_session_expired`, `my_kp_narrow_large_text`, `my_kp_signed_in`, `my_kp_signed_in_empty`, `my_stay_expanded_orders` | Live account transitions, notices, saved count, roles, registered sessions, contributions, ticket and add-on rows; unprovided accommodation/fulfilment data is explicitly unavailable. |
| `contact_sharing_editor_preview`, `contact_sharing_qr_recipient`, `saved_contacts_directory`, `saved_contacts_dark_theme` | Explicit field selection, exact disclosure preview, QR and copy, local import/search/filter and dark directory. No inferred social/profile data or native scan/export contract. |
| `book_before_publication`, `book_library_downloads`, `book_reader_appearance`, `book_table_of_contents` | Official unpublished state, clearly separate test library and revision indicator, reading controls, contents and session bookmarks. No official EPUB/PDF is published. |
| `settings_dark_colour_blind_on`, `settings_google_calendar` | Grouped preferences, theme and accessibility examples, offline and About. Calendar connection is shown as unavailable until consent/sync exists. |
| `info_about`, `practical_guide_index`, `ready_for_offline_use`, `venue_map_room_details` | Info index, searchable practical topics, real offline coverage and maps. Debug includes the two local venue plans when installed; conference room annotations and final approved distribution are pending. |

## Guardrails

- Use local UI tokens and the bundled Stitch typefaces. Preserve readable layouts at narrow widths and large text sizes, light/dark/system appearance, accessible touch targets, and textual status alongside colour.
- The current app covers **Knudepunkt**. Do not copy unofficial pre-conference content, fictional room details, speaker profiles, or demo dates from HTML.
- Real data takes precedence over screenshot text. Operational registration, official book publishing and accommodation workflows are not substituted by hardcoded screenshots or invented API responses.
- Local preview assets and code changes have not been published.
