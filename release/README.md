# iPhone release handoff

The public target is a standalone planner. Its XcodeGen specification compiles the same Swift files without PC_COMPANION. It uses generated Info.plist settings and excludes the personal build's local networking exception, WhatsApp library, PC key and group discovery. Keep personal builds separate from production data when switching signing teams.

## Build and submit

1. Confirm the Apple Developer Program team, registered bundle identifiers, app name and availability. Register the main app, NextDeadline and ShareDeadline extension IDs and enable the same App Group on all three. The project uses group.com.parik.assignment-sync. If you change it, update SharedStorage.swift and Store/Shared.entitlements together. Use an Apple signing team that owns these IDs.
2. Verify the approved bookmark icon in Store/Assets.xcassets/AppIcon.appiconset and check its appearance on a device. Confirm the approved privacy policy and support page are public without a login. Update links in Intake.swift if hosting changes.
3. On macOS with a supported Xcode and XcodeGen, run the commands below from ios-app. Select the team under Signing & Capabilities and use automatic signing. Check that PC_COMPANION is absent in Release and PrivacyInfo.xcprivacy is bundled once.

```sh
xcodegen generate
open AssignmentSync.xcodeproj
```

4. In Xcode build for a generic iOS device, Product → Archive, validate and distribute via App Store Connect. A development-signed xtool app is not an App Store archive. Use a separate test device or back up before replacing an existing personal build.
5. Test through TestFlight on a clean phone. Capture real screenshots of the list, import preview and review flow using fictional data. Check large type, dark mode and VoiceOver. Complete age rating, export compliance, pricing, privacy disclosures, screenshots and reviewer contact. Confirm user-provided credentials and the selected model comply with provider terms and current App Review rules. Avoid purchase links. Submit only after the owner approves these disclosures.

## Release checks

- Verify the shared container on an actual device. Share fictional text from Notes, reopen Assignment Sync, verify it appears exactly once and cancel before analysis. Test an imported screenshot, a scanned PDF and cancellation of the study plan prompt. Add a widget, verify its deadline, then mark the task submitted and check the next timeline. Test an alert on a future event and verify the calendar date picker. Confirm the archive embeds both signed extensions.

- With no PC, account or key, enter two fictional tasks manually. Bookmark one, relaunch and check Saved. Check the visible count after filtering. Confirm Add All in Saved schedules only that task. Deny one permission, then retry after granting access. Check one event and one reminder, retry Add All and test both removal choices. Removing a bookmark alone must leave both entries intact.
- Use an unzipped UTF-8 text export and pasted text. Cancel AI sharing and check zero requests. Test invalid keys, offline mode, a valid personal test key, an extension and multiple deadlines. Review exact source excerpts, time zones, duplicates, local deletion and key replacement/deletion. Check large files and the 20,000-character limit.
- Inspect the archive privacy report. Review provider retention, account linkage, user content, identifiers and diagnostics with the owner before completing App Privacy. The manifest declares app-only defaults access and no tracking. It does not decide third-party disclosure answers.
- Provide review access for optional AI through a dedicated restricted test credential in private review notes if needed. Never include a shared production key in source, app assets, screenshots or public documentation.

## Suggested listing

**Assignment Sync**  
**Subtitle** — Class deadlines in one place

Turn class announcements into a deadline list. Enter tasks by hand or review an excerpt with your own OpenRouter key. Check the dates, then add events and reminders together. Remove saved items from inside the app. Manual entry works offline. Optional AI uses your own account and may incur charges.

**Review notes** — No login or computer required. Tap Add deadlines → Enter a deadline manually. Enter a title and date, save to list, then use Add All. Only the optional AI feature needs OpenRouter credentials. The app does not access WhatsApp accounts or read messages in the background.
