# Assignment Sync privacy policy

Effective December 13, 2026. This policy describes the standalone iPhone app published by NanoSolver.

## On this device

You can enter deadlines without an account, network connection or API key. Text you paste or select through Files is held in the import screen until you leave it. The app saves the deadlines you accept, including any source excerpts, in protected app storage. Device backups may include app data. Preferences and references to saved events and reminders are stored in app defaults. There are no advertising, analytics or tracking SDKs.

## Optional AI analysis

Only after you choose **Allow and analyze**, the app sends the editor contents, reference timestamp, time zone and extraction instructions to OpenRouter over HTTPS using your personal key. OpenRouter routes the request to a Gemini model provider. OpenRouter receives the key for authorization, your network address and request metadata. Usage may be billed to your account. The developer does not operate a proxy or receive a copy of your request.

The key stays in the device Keychain, accessible when unlocked, and does not sync to other devices. Remove names, contact details and other private content before submitting text. Only share material you have permission to send. Providers may retain or use data for model improvement depending on their terms and settings. Review [OpenRouter’s policy](https://openrouter.ai/privacy) and your provider settings. Contact the provider for deletion of previously submitted data.

## Calendar, Reminders and deletion

Bookmarks save a protected local copy of an assignment and its available source history for offline viewing. Tap a filled bookmark to remove that copy from Saved. The original Inbox entry and any Calendar or Reminders copies are separate.

Only **Add All** requests full Calendar and Reminders access to create or update items. The app uses stored identifiers to find items for updates and removal. Notes may contain source text. Apple or another configured account provider may sync these entries to other devices or shared calendars. Review your default destination accounts before saving.

Use **Remove…** to remove saved copies, then **Delete from list** to delete a local deadline. Use **API key & privacy → Delete key** before uninstalling. Deleting a local key does not revoke it at OpenRouter. You can revoke Calendar and Reminders access in iOS Settings.

## Contact

For privacy or support questions, [contact NanoSolver through the project](https://github.com/NanoSolver/assignment-tracker-whatsapp-ios/issues). Do not include API keys, private messages or personal data in a public issue.

The optional personal development build includes a separate PC listener, described in the [project documentation](README.md). The App Store target excludes that integration.
