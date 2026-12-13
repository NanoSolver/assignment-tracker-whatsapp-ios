# Assignment Sync

For a private always-on listener, see [cloud setup](listener/CLOUD.md). The optional HTTPS dashboard supports iPhone Home Screen notifications and runs independently of the development-signed app.

## Standalone iPhone app

**Calendar** shows deadlines by day. **Mark submitted** records progress inside Assignment Sync and removes the item from pending scheduling and the next-deadline widget. It does not submit work to a teacher or edit Apple Reminders. Tap **Submitted** to undo. Choose the Calendar alert lead time in Settings before scheduling.

Use **Add deadlines** to paste a message, pick a screenshot or open a PDF (up to 20 pages, 15 MB) or plain text file. Recognition runs on-device. Review the excerpt before AI analysis. For a future assignment, **Study plan** can request a suggested schedule using your personal key.

On builds with the shared App Group, share plain text from the iOS share sheet to Assignment Sync and open the app to review it. If WhatsApp doesn't offer Share for a message, use Copy and paste it, or import a screenshot. These actions do not grant access to the rest of WhatsApp. The **Next deadline** widget shows the next unsubmitted deadline after opening or refreshing the app.

**Inbox** shows entered, imported and (in the companion build) fetched deadlines. Tap a bookmark or choose **Save visible assignments** in the ellipsis menu. **Saved** keeps protected offline copies across launches, even if the PC is unavailable. A successful sync refreshes matching copies by assignment ID. A group or assignment disappearing from the PC does not erase your saved copy. Tap the filled bookmark to remove it from Saved. This leaves Calendar and Reminders alone.

Use search and the deadline menu to narrow the current tab. **Add All** applies only to the pending items shown there. Its count reflects that selection. Open **Settings** for privacy, personal keys and the optional PC address.

Open **Add deadlines** for offline manual entry, pasted messages or an unzipped UTF-8 text export. AI analysis is optional. Save your personal OpenRouter key in **API key & privacy**. Review the excerpt before sharing and check the returned deadlines before saving to the local list. **Add All** is the only action that writes events and reminders. The key never comes from the listener or repository.

The [App Store build guide](release/README.md) covers the standalone Xcode target and pre-submission checks. See the [privacy policy](PRIVACY.md). For a standalone SwiftPM compile check run `ASSIGNMENT_STANDALONE=1 xtool dev build` in ios-app. The default xtool build also includes the personal PC companion below.

## Personal PC companion

A PC listener reads one selected WhatsApp Community sub-group through a Linked Device, extracts dated class work with Gemini, and serves it to an iPhone app. The app lets you review each item before adding it to Calendar and Reminders. The listener never calls WhatsApp send or read-receipt APIs.

## Project layout

```text
listener/
  .env.example
  package.json
  src/index.js       WhatsApp connection and HTTP API
  src/api.js         HTTP routes
  src/extract.js     Gemini classification and date extraction
  src/messages.js    text/caption and timestamp handling
  src/store.js       persistent deduplication and assignments
ios-app/
  Package.swift
  xtool.yml
  Info.plist
  Sources/AssignmentSync/...
```

## 1. Run the PC listener and find the group JID

1. Install Node.js 20 or newer. In PowerShell, go to `listener` and run `npm install`.
2. Copy `.env.example` to `.env` (`Copy-Item .env.example .env`). Set `OPENROUTER_API_KEY` for OpenRouter, which defaults to `google/gemini-2.5-flash-lite`. You can change `OPENROUTER_MODEL` to another model supporting structured JSON schemas. Alternatively, leave the OpenRouter key blank and set `GEMINI_API_KEY` for direct Google AI Studio access to `gemini-2.5-flash` where available. The selected service receives each target group text or caption and its timestamp. Set `TIME_ZONE` to your class's IANA timezone, such as `Asia/Kolkata`.
3. Leave `TARGET_GROUP_JID` empty for the first run and run `npm start`. Scan the terminal QR from WhatsApp on your phone: **Settings → Linked devices → Link a device**. The listener saves the session in `listener/auth_info/`.
4. Once connected, the listener prints every participating group and its exact `...@g.us` JID. Community sub-groups are labeled with their parent community JID where WhatsApp supplies that metadata. Copy the **sub-group** JID into `TARGET_GROUP_JID` in `.env`, then restart `npm start`. Only messages whose `remoteJid` equals that JID are processed.
5. Leave the terminal open while the PC is on. It handles live `notify` messages and `append` messages delivered during WhatsApp's catch-up sync after reconnecting. The PC does not need to run continuously. Offline history delivery is controlled by WhatsApp and is not guaranteed for an unlimited period; open the listener periodically and check the app for missing deadlines.

The listener binds HTTP to `0.0.0.0:3000`. On the PC, `http://localhost:3000/assignments` should show a JSON array. Run `ipconfig` to find the PC's Wi-Fi IPv4 address, then on the iPhone (same Wi-Fi) open `http://<PC-IP>:3000/assignments` in Safari to verify reachability. If Windows Firewall asks, allow Node.js on **private networks**. The API has no authentication, so use it on a trusted private network and do not forward port 3000 to the internet.

The store is `listener/assignments.json`; processed message IDs and detected assignments persist across restarts. The WhatsApp session and `.env` contain credentials and are ignored by Git. Messages are sent to Gemini only after the exact target-group filter. Text and captions are supported; attachments themselves are not analyzed.

## Chat map and earlier deadlines

Open [Chat map](http://127.0.0.1:3000/map) on the listener PC (adjust the port if needed). Search for a group under its community, check it and save. The first selection starts from `TARGET_GROUP_JID`. Saved selections in `assignments.json` take precedence afterward. Only groups are listed. Unchecking stops future analysis and hides their rows without deleting local records. Settings are loopback-only. The assignments API itself is still unauthenticated and intended for a trusted private network.

The listener processes history batches WhatsApp supplies and live or catch-up upserts. Linking does not guarantee a complete archive. To read older work, export that group without media in WhatsApp, extract the text file, choose the matching group and date order, and preview. Numeric D/M/Y and M/D/Y timestamps use `TIME_ZONE`. The start filter uses midnight UTC. Check the count and sender list before choosing **Analyze messages**. Preview stores sender labels locally. Analysis can cost one provider request per new text or caption and includes relevant prior deadlines. Reimporting the identical export skips processed rows. Live messages and exports lack shared IDs, so overlapping sources may duplicate items.

Under **Confirm teachers**, save a distinct label for each known teacher before analyzing history. Live senders appear after their first message. Match their label to the corresponding export name only after checking identity. Export display names are not authenticated. Unconfirmed posts can create deadlines but cannot revise existing ones. Labeling a sender later does not replay processed messages. Matching uses up to 20 recent prior assignments from that teacher and group, or a quoted assignment. Ambiguous changes and out-of-order batches may need manual review.

Tap **Sync** and expand an announcement to review dates and source text. Approve changes to update saved items on that iPhone. If an item was deleted or its local identifier is unavailable, the app creates a replacement.

## 2. Build and install the iOS app

1. On Windows, set up **WSL 2** and follow [xtool's Linux/Windows installation guide](https://github.com/xtool-org/xtool/blob/main/Documentation/xtool.docc/Installation-Linux.md). Install Swift and xtool **inside WSL**, complete `xtool setup`, and configure iPhone USB passthrough with `usbipd-win` as the guide describes. On Linux, follow the same guide without WSL. This package targets iOS 17 or newer.
2. Connect your iPhone by USB, unlock it, and trust the computer when prompted. On Windows, install Apple Devices. If USB passthrough connects but xtool stalls at **Connecting**, set WSL to mirrored networking with `[wsl2]` and `networkingMode=mirrored` in `%USERPROFILE%\.wslconfig`, then run `wsl --shutdown` once. Keep the iPhone connected to Windows and use `export USBMUXD_SOCKET_ADDRESS=127.0.0.1:27015` in Ubuntu. Confirm `idevice_id -l` lists the phone. Sign in to your Apple ID when xtool requests it.
3. In the WSL or Linux shell, go to this project's `ios-app` directory and run `xtool dev run --usb`. For this Windows workspace the path is `cd "/mnt/c/Users/parik/OneDrive/Documents/ChatGPT/assignment listener/ios-app"`. xtool builds, signs, and installs the app. If prompted, enable **Developer Mode** on the iPhone and rerun the command; trust the developer profile in **Settings → General → VPN & Device Management** if iOS asks.
4. Open **Assignment Sync** on the iPhone. Enter `http://<PC-IP>:3000`, tap **Sync**, and review the course, title, due date, and notes. Only **Add All** creates or updates Calendar events and Reminders. **Sync** only loads assignments. Grant full Calendar and Reminders access when prompted.

Calendar events are one-hour blocks ending at the due time, with an alarm 24 hours before the due time. Reminders get the same due date and time. Both include WhatsApp text. The app stores local EventKit identifiers and revisions after each successful save, then calls `POST /assignments/:id/synced`. Retry a failed acknowledgment with **Add All**. If the server returns 409, refresh to review a newer deadline.

### Remove saved items

Tap **Remove…** on a saved assignment. Choose **Remove Reminder Only** to keep the event, or **Remove Event and Reminder** to remove both. Assignment history stays available. This iPhone skips removed assignments, including later revisions, until you tap **Include in Next Add All** and then **Add All**. Removal uses identifiers stored on this iPhone and does not reset the PC acknowledgment.

## API

- `GET /assignments` returns all detected assignments, including `synced` status.
- `POST /assignments/:id/synced` marks an existing assignment synced and is safe to repeat; an unknown ID returns 404.

## Troubleshooting

- **Missing messages during catch-up** — The listener accepts live and offline deliveries. Automatic resend requests for failed decryption are disabled because rejected requests can crash Baileys 6. Check WhatsApp for deadlines in messages that could not be decrypted.

- **No QR:** A saved `auth_info/` session reconnects without a QR. If WhatsApp logged it out, stop Node, remove that folder, then restart and relink.
- **No assignments:** Verify the exact sub-group JID, the Gemini key, and that messages contain an identifiable deadline. The console prints Gemini processing errors. Gemini can misread ambiguous dates; review each item before adding it.
- **iPhone cannot connect:** Keep Node running, verify both devices are on the same Wi-Fi, use the PC's current IPv4 address, and allow private-network firewall access. Some guest networks isolate devices.
- **Calendar or Reminders permission denied:** Enable full access in iPhone **Settings → Privacy & Security → Calendars/Reminders**, then retry.
