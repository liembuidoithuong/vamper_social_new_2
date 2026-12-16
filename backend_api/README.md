# Party room media configuration

## Telegram-style group chat

Import `../add_telegram_group_chat.sql` once after the existing
`vamper_social.sql` dump. The migration creates group metadata, members,
roles, messages, reactions, read receipts, invites, join requests, pinned
messages, moderation events, topics, polls, and a shared group chat theme.

The authenticated Flutter app calls `group-chat.php` through the
`ApiConstants.groupChat` endpoint. Supported actions include `create`, `list`,
`get`, `update`, `join`, `leave`, `add_member`, `remove_member`, `set_role`,
`members`, `set_theme`, `send_message`, `sync`, `mark_read`, `react`, `edit_message`,
`delete_message`, `pin_message`, and `unpin_message`.
If a group request returns HTTP 500, its response includes a sanitized
SQLSTATE/driver diagnostic code and a `Reference` ID. For full server-side
details, find the matching `Group chat API error [ID]` entry in the PHP/Apache
error log. The response does not expose SQL statements or filesystem details.

The API also initializes the tables automatically on first use, but the SQL
migration is recommended for an explicit schema deployment and for MySQL
foreign-key integrity. The database account needs `CREATE` and `ALTER`
permissions for additive first-use initialization and the shared theme column.
Members can select a shared theme; each group's current theme is synchronized
with message polling. Text messages and built-in stickers are stored as group
messages. GIFs and images are validated and saved under `api/uploads/messages`,
videos under `api/uploads/videos`, and supported documents under
`api/uploads/files`; each attachment is limited to 10 MB. Image uploads support
JPEG, PNG, and WebP; video uploads support MP4, MOV, and WebM; documents support
PDF, TXT, CSV, DOC/DOCX, XLS/XLSX, and PPT/PPTX. The API directory's
`.user.ini` and the web server/reverse proxy must allow the configured 10 MB
upload and 16 MB request body.

Party voice and screen sharing use LiveKit. Configure these variables in the
PHP-FPM/Apache environment on the API server; do not put the API secret in
Flutter, the SQL dump, or a public `.env` file:

```text
LIVEKIT_URL=wss://your-project.livekit.cloud
LIVEKIT_API_KEY=your-livekit-api-key
LIVEKIT_API_SECRET=your-livekit-api-secret
```

Pass the variables through the PHP-FPM pool if its environment is cleared, then
restart PHP-FPM or Apache. If the server does not provide all three values,
chat, seats, reactions, and presence still work, but
the app will report that voice and screen sharing are unavailable. The backend
issues short-lived room tokens. Microphone publishing is limited to speaker
seats; screen sharing is limited to the host or a seated participant explicitly
approved by the host. A host or co-host can lock a participant's microphone.

## Chat GIF and keyboard sticker uploads

Chat accepts GIFs up to 10 MB and still image stickers up to 5 MB. The API
directory includes `.user.ini` with `upload_max_filesize=12M` and
`post_max_size=16M` for PHP-FPM/FastCGI hosts that honor per-directory PHP
settings. Allow up to 16 MB request bodies in the web server or reverse proxy
as well. For Nginx, set `client_max_body_size 16m`; on shared hosting, configure
the equivalent PHP and request-body limits in the hosting control panel.

Some hosts disable `.user.ini` overrides or cache them for several minutes.
If uploads still report a server limit, set these values in the active PHP
configuration and reload PHP-FPM/Apache. The API now returns the specific PHP
upload error and configured limit instead of a generic failure.

## Profile appearance

Profile themes and animated effects are stored with the optional profile
details. The profile API adds the theme/effect columns to
`user_profile_details` on first use and includes these appearance choices in
public and private profile headers; private profile posts and details remain
protected by the existing privacy rules.

## Shared Party music

The Party host can upload an MP3, MP4 with a supported audio track, M4A, AAC,
or WAV file up to 10 GB. Uploads use verified 8 MB chunks and can resume when
the host selects the same file again; incomplete sessions expire after 24
hours. The API stores completed files in `api/uploads/party_music`, sends
members a signed, short-lived stream URL, and synchronizes play/pause/stop
state through Party polling. Every client plays the protected file locally;
music is not published as a LiveKit audio track.

The host can also add a YouTube, TikTok, or Spotify link. Each member plays the
provider's official embedded player, with Party controls synchronizing track
selection and play/pause. Playback position is approximate where the provider
supports it; Spotify playback may require a tap or an eligible Spotify account
on each device. Vamper does not download, extract, or rebroadcast media from
these platforms. Provider availability, ads, regional restrictions, and
playback policies apply independently on each device. This provider playback
is not a LiveKit audio track.

The PHP process needs write access to the music upload directory and a 64-bit
runtime. The API creates its Party music tables on first use and upgrades the
asset size column to `BIGINT`; the database user therefore needs `CREATE` and
`ALTER` permissions. Configure PHP for individual chunks, not the full file:
`upload_max_filesize=8M`, `post_max_size=12M`, and `max_input_time=0`. Configure
the web server or reverse proxy to accept request bodies of at least 12 MB
(for Nginx, `client_max_body_size 12m`). The host must have at least 10 GB of
free disk space for a single maximum-size upload, plus room for other active
uploads and retained assets. Full completed files and stream links expire
after seven days; incomplete upload chunks expire after 24 hours. Expired
files are removed in batches on subsequent uploads. To enforce storage
retention even when no new music is uploaded, schedule
`php backend_api/scripts/cleanup-party-music.php` to run daily. Apache
deployments block direct access with the included `.htaccess`; Nginx
deployments must also deny direct requests to
`/api/uploads/party_music/`.

The Party screen-share controls are temporarily hidden in Flutter. Existing
LiveKit server permissions and Android capture code are left in place.

## Admin portal

The PHP admin portal and API use the `VAMPER_DB_HOST`, `VAMPER_DB_NAME`,
`VAMPER_DB_USER`, and `VAMPER_DB_PASSWORD` environment variables when present.
The existing local defaults remain `localhost` / `vamper_social` / `root` /
empty password. Set production credentials in the PHP-FPM/Apache environment,
not in source control.

On the first admin login, additive migrations create `admin_accounts`,
`admin_audit_log`, and `vpc_ledger`, add report-review metadata and the
`shop_items.is_active` flag, and preserve existing accounts and purchases. The
PayPal checkout endpoints create their own order and idempotency tables on
first use.
Existing `users.role = 'admin'` accounts are initialized as `super_admin` so
they retain access. The database account needs `CREATE` and `ALTER` privileges
for this one-time initialization. No database reset or full SQL import is
required. Existing sessions are invalidated by the admin-only session cookie.

The **Quản Lý Phòng Party** tab lists live and closed rooms with search and
pagination. Super admins and moderators can create rooms, edit room details,
open or close rooms, and permanently delete a room and its associated chat and
presence data. Admin-created rooms use the signed-in admin account as host.
When LiveKit is configured, closing or deleting a live room also asks LiveKit
to terminate its media room.

Audio monitoring is listen-only, restricted to super admins, and available only
for live rooms. It uses a short-lived LiveKit token without microphone or data
publishing permission and does not record audio. While monitoring is active,
Party clients display a visible banner naming the admin. The monitor session
is also written to the admin audit log; its visible room status expires within
30 seconds if the admin connection ends unexpectedly.
The admin browser loads the pinned LiveKit JavaScript SDK (`2.24.1`) from
jsDelivr for playback, so that host must be reachable from the admin browser.

Admin sessions use password hashes only, CSRF tokens, role permissions, and
audited write actions. User and post moderation is reversible; user deletion
has been removed. VPC adjustments, shop purchases, gifts, and sandbox top-ups
are recorded in the additive VPC ledger. Older coin activity is intentionally
not backfilled because trustworthy before/after balances are unavailable.

The super-admin-only **Quản Lý Thiết Bị** tab records an app-installation UUID
for email registration, OTP verification, social sign-in, and API sessions.
It lists linked accounts and recent activity, can block/unblock an installation,
and revokes its active API tokens when blocked. Account-creation enforcement
starts disabled; when enabled, the configured account limit applies to new
email and social accounts, while existing accounts can still sign in from an
updated app. Older app versions without a device ID cannot sign in while
enforcement is enabled. The ID is stored in app preferences, not derived from
IMEI or another hardware identifier; reinstalling/clearing app data or a
modified client can change or spoof it, so this is an anti-abuse signal rather
than proof of physical-device identity. Device tables and the `api_tokens`
device column are created additively on first use; the database account needs
`CREATE` and `ALTER` privileges.

## User moderation notifications

Admins with user-management permission can send a warning with a reason from
the Users tab. Locking or unlocking an account also records an in-app
notification and an audit entry in the same transaction. The app displays
these notices through its existing notification polling; a locked user can
still read their own account notice, and the login error shows the latest
lock reason. This is in-app notification delivery, not remote push.

## Account security and app settings

The app's notification switches control the in-app notification poller, which
runs only while the app is active; they do not enable background push delivery.
Account warnings, lock/unlock notices, and comment moderation notices remain
visible when ordinary in-app notifications are disabled. The privacy switches
for profile visibility, search discovery, online status, and direct messages
are saved to the authenticated user's settings and enforced by their API
endpoints. Private profiles still expose the account name, profile photo,
profile frame, and cover photo. Bio, personal details, photo galleries, and
posts are limited to the owner and mutual followers. The profile and photo
upload endpoints create the `users.cover_photo` column on older databases.
The existing `upload-photo.php` endpoint accepts `photo_type=cover` for a
JPG, PNG, or WebP cover image up to 5 MB.

Authenticator-based two-factor authentication is available from Settings.
Before users can enable it, generate and configure a dedicated key in the
PHP-FPM/Apache environment on every API host:

```text
VAMPER_TOTP_ENCRYPTION_KEY=<at least 32 random characters>
```

For example, generate a random value with `openssl rand -hex 32` and configure
it in the server's environment manager; do not commit it or share it with the
app. Keep the same key across API hosts and backups. Losing or changing it
makes stored authenticator secrets unreadable, and two-factor sign-in will fail
closed until the key is restored. Users must add the displayed key to an
authenticator app and verify a current six-digit code to enable protection.
Password and existing social sign-ins both require that code once enabled.
The API database user also needs `CREATE` permission for the additive
two-factor and login-challenge tables. Active sessions can be inspected and
other API tokens revoked from Settings. Follower alerts are controlled by the
follower switch; Party gifts and `party_*` alerts are controlled by the Party
switch; critical account and moderation notices remain visible.

## AI moderation

The **AI Kiểm Duyệt** admin tab supports OpenAI, Gemini, Anthropic, Mistral,
DeepSeek, Groq, and custom OpenAI-compatible chat-completions endpoints. The
first three use their native request formats; Mistral, DeepSeek, Groq, and
custom endpoints use the OpenAI-compatible format. Other native APIs require
a provider adapter; there is no universal wire protocol for every AI service.
Select a model that supports image input to moderate uploaded images.

AI is off by default. When enabled, new posts and comments are held out of
public view until moderation finishes. Scores at or above the configured
review threshold stay hidden for admin review; scores at or above the
auto-hide threshold are automatically hidden. Lower-risk content is published.
Authors are notified when comments are held or hidden; auto-hidden comments
also generate an account warning, but AI never bans accounts. User-facing
moderation notifications are in English. Admins can
approve/hide posts and comments, inspect explanations, retry failed jobs, and
continue handling reports through the existing report queue. Recent post text
and account signals are included to help identify spam patterns; report counts
are signals only, not proof.
The moderation policy is sent as a system instruction separately from the
JSON-encoded user content and context. This reduces prompt-injection influence
but cannot eliminate it; low-confidence results remain hidden for human review.
Edited posts are hidden and re-enqueued while moderation is enabled.

### Text filters and local image checks

The AI Kiểm Duyệt page has separate **Kiểm duyệt AI** and **Kiểm duyệt ngôn từ
thủ công** tabs. The manual tab manages system-wide blocked words/phrases and
shows 100 terms per page. The API rejects matching comments and posts with HTTP
422, independently of whether paid-provider AI moderation is enabled. Users can
maintain up to 50 personal terms in the post composer; those terms apply only to
that user's posts. The Flutter checks are an immediate convenience, while the
authenticated API is authoritative. Filter tables are created additively on
first use.

Admins can import a newline-separated list into the system-wide filters from
`.txt`, Word `.docx`, or text-based `.pdf`; imports merge with the existing list
and skip duplicates. Each non-empty line must be 2–120 characters. A file is
limited to 10 MB, 20,000 lines, and 10,000 unique terms. DOCX import needs the
PHP DOM and ZipArchive extensions (or `unzip` on the API server). PDF import
needs Poppler's `pdftotext` executable available to the PHP process. Scanned
PDFs require OCR and are not supported. Older binary Word `.doc` files should
be saved as `.docx` before importing.

Optional image screening uses Ollama on the **same host as PHP**. Install
Ollama there, start its service, and pull an image-capable model, for example:

```text
ollama serve
ollama pull qwen2.5vl:3b
```

In the AI Kiểm Duyệt tab, enable local image checking and enter the installed
model name. The API defaults to `http://127.0.0.1:11434`; if configured
explicitly, `VAMPER_OLLAMA_URL` must still use HTTP loopback (`127.0.0.1` or
`::1`). Do not expose Ollama to the public internet. If PHP runs on a different
machine from Ollama, this loopback-only integration will not connect; run the
service beside PHP instead. Once enabled, uploads and edits containing images
are checked synchronously, and an image flagged as sensitive, an uncertain
classification, or an unavailable model rejects the operation. This can take
up to two minutes per image; leave the setting off until the model is installed
and responding. Local model classifications are probabilistic and should not
be treated as perfect detection.

If the provider is unavailable, disable AI moderation in the admin tab to allow
new comments to post without waiting for the worker. Existing queued comments
remain hidden until processed or manually approved/hidden by an admin. Do not
manually decide a job while its worker status is `processing`.

Provider API keys are encrypted with AES-256-GCM in the database. Generate a
dedicated 32-byte key and set its base64 value in the PHP-FPM/Apache environment
on every API/admin host; never commit it or put it in the database:

```text
VAMPER_AI_ENCRYPTION_KEY=<base64 output of openssl rand -base64 32>
```

Changing or losing this key makes existing encrypted provider credentials
unreadable; configure the key consistently on all hosts before saving API
credentials. The AI Kiểm Duyệt tab keeps a list of saved provider/model
profiles; admins can activate, edit, or delete profiles there. Saving a model
also makes it active. Existing single-model settings are migrated into the
saved-model list automatically. An active model cannot be deleted while AI
moderation is enabled. Provider endpoints must use HTTPS and resolve to public IP
addresses. The worker sends post/comment text and relevant context to the
selected provider; post images may also be sent (up to four images, 5 MB each).
Obtain appropriate privacy notice and consent and review the provider's data
retention terms before enabling external analysis.
For a private-network/self-hosted OpenAI-compatible endpoint, the server
operator may explicitly set `VAMPER_AI_ALLOW_PRIVATE_ENDPOINTS=1`; leave it
unset for external providers. Only super admins can configure this endpoint.
Use HTTPS with a valid certificate even on a private network.
OpenAI-compatible integrations must accept `/v1/chat/completions` requests
with system and user messages and return the moderation JSON in
`choices[0].message.content`. A generic n8n webhook or native Ollama endpoint
does not necessarily implement this contract; expose an authenticated HTTPS
adapter that maps requests and responses. Do not expose an unauthenticated
Ollama instance to the public internet.

The PHP API does not perform slow model calls during post or comment creation.
Configure a server cron to process moderation jobs every minute, for example:

```text
* * * * * cd /path/to/project && php backend_api/api/process-ai-moderation.php 20
```

Failed jobs are retried up to three times and remain available to admins.
Database migrations create `ai_moderation_settings` and
`ai_moderation_jobs` additively. Model scores are probabilistic; monitor false
positives and adjust thresholds. Keep human review available and do not treat
AI scores or user reports alone as definitive evidence of an account violation.

The Wallet & Transactions admin tab retains the legacy Polygon USDC and
Solana SOL profiles and also supports custom crypto methods. Finance admins
can configure EVM native coins/tokens and Solana native/SPL assets for custom
testnet or mainnet networks, including RPC, chain ID or genesis hash, receiving
address, decimals, confirmation threshold, expiry, and USD pricing. Enabling a
custom method checks its RPC network and token contract/mint first. The app
uses the saved method ID to create and verify orders; each order snapshots its
network and asset settings so later admin edits do not change open checkouts.
Custom methods and orders are stored in `crypto_payment_methods` and
`configured_crypto_checkout_orders`; transaction references are reserved in
`crypto_payment_references` across legacy and configured checkouts to prevent
double-crediting. Legacy payment settings and endpoints remain available for
existing orders. RPC URLs are visible to finance admins,
so do not put provider secrets in them or share screenshots containing
credentials. Configured RPC hosts must resolve to public IP addresses.

The super-admin-only **Quản Lý Quảng Cáo** tab stores AdMob app and ad-unit IDs
for Android and iOS, test/production mode, the master enable flag, and the
configured rewarded-coin amount. `api/get-admob-config.php` exposes only these
public ad identifiers and settings; it does not expose Google credentials or
payment details. The Flutter Google Mobile Ads SDK still needs native app IDs
in AndroidManifest.xml / iOS Info.plist and app-side ad placements before any
ads can render. Flutter Web/Chrome is not supported by that SDK. Keep test mode
and test ad-unit IDs enabled while developing.

Rewarded VPC credit is server-verified. For each real rewarded ad unit, configure
AdMob Server-side verification with callback URL
`https://vamper.xyz/vamper_api/api/admob-reward-ssv.php`, reward item `VPC`, and
the same reward amount configured by the admin. The backend verifies Google's
signed callback, validates a one-time app reward session, and writes the credit
to the user's balance and VPC ledger. Test ads intentionally never credit VPC.

PayPal checkout is disabled in the API and its admin configuration has been
removed. Existing PayPal order verification remains available for checkouts
created before it was disabled.

Legacy PayPal credentials, if present, remain server-side only. Never put
PayPal client secrets in Flutter, SQL, or source control:

```text
PAYPAL_SANDBOX_CLIENT_ID=your-sandbox-client-id
PAYPAL_SANDBOX_CLIENT_SECRET=your-sandbox-client-secret
PAYPAL_LIVE_CLIENT_ID=your-live-client-id
PAYPAL_LIVE_CLIENT_SECRET=your-live-client-secret
PAYPAL_RETURN_URL=https://api.example.com/api/paypal-return.php
```

PayPal credentials are retained above for reference, but the create-order API
returns unavailable while the PayPal checkout kill switch is off.

## Polygon USDC coin top-ups

The app supports native Circle USDC on Polygon PoS (chain ID `137`), not
bridged `USDC.e`. Set these variables in the production PHP-FPM/Apache
environment until an admin profile is saved; after that, the admin profile
overrides them. Never put an RPC provider key or wallet seed/private key in
the app or source control:

```text
POLYGON_USDC_ENABLED=0
POLYGON_USDC_NETWORK=mainnet
POLYGON_RPC_URL=https://your-polygon-rpc-provider.example
POLYGON_USDC_RECEIVER_ADDRESS=0xYourPublicReceivingAddress
POLYGON_USDC_MIN_CONFIRMATIONS=64
```

Use an HTTPS RPC endpoint and a dedicated receiving address controlled by the
project owner. The receiving address is public; its private key must remain
offline or in a properly secured wallet. The server does not need the wallet's
private key. The API only enables checkouts when cURL, a valid HTTPS RPC URL,
a valid non-zero receiving address, and a confirmation threshold of at least
64 are configured and the profile is enabled. Network-specific settings are
managed in the admin portal.

Each checkout is valid for 24 hours and receives a unique exact USDC amount
whose fractional difference from the package price is less than `0.01 USDC`.
The app displays the exact amount and recipient. Users must send native USDC
over Polygon PoS and pay the network fee in POL. The API checks the chain,
official USDC contract, transfer recipient, exact amount, receipt status,
checkout time window, and confirmations; it credits the wallet and ledger in
one database transaction and prevents reuse of a transaction hash. Do not
credit from screenshots or manually supplied amounts.

### Test safely on Amoy

Use a separate staging backend and staging database. Never enable Amoy
test-token checkout on the production database, because successful test
payments add test VPC to the connected database.

```text
POLYGON_USDC_ENABLED=1
POLYGON_USDC_NETWORK=amoy
POLYGON_RPC_URL=https://polygon-amoy.drpc.org
POLYGON_USDC_RECEIVER_ADDRESS=0xYourStagingWalletAddress
POLYGON_USDC_MIN_CONFIRMATIONS=64
```

The app identifies Amoy as a testnet and warns users not to send mainnet funds.
Get test POL from the [Polygon faucet](https://faucet.polygon.technology/) for
gas, and test USDC on Polygon PoS Amoy from the
[Circle faucet](https://faucet.circle.com/). Circle's Amoy USDC contract is
`0x41E94Eb019C0762f9Bfcf9Fb1E58725BfB0e7582`; mainnet uses a different token
contract. Test-token top-ups are recorded as `sandbox_mock`.

After testing the create-order, exact-amount, transaction-hash, confirmation,
duplicate-submit, and balance/ledger flows on staging, configure a separate
mainnet receiver/RPC and only then explicitly enable mainnet. Blockchain
transfers are generally irreversible; incorrect network, token, address, or
amount may be unrecoverable. Review applicable legal, tax, and app store
requirements before accepting payments.

The Coin Store can display fresh CoinGecko market references for the currently
enabled legacy payment assets (SOL and USDC). The displayed quote includes its provider
timestamp and can be manually refreshed; a quote-feed outage does not disable
checkout. Testnet assets have no real market value. Solana order amounts use a
separate quote captured and locked when the order is created. Solana USDT is
not enabled for new checkouts.

The Coin Store's top-up history lists completed crypto payments alongside
open checkouts. Completed payments are ordered by credited time, newest first;
open checkouts can be reopened with their original amount, network, token, and
recipient. After a signature is submitted, the app automatically rechecks
pending confirmations and temporary RPC failures for a limited time; users
must not resend the payment. Expired orders remain available for verification
only; the payment must have been sent before the order's original expiry. The
five-open-order per-user limit remains in place as a safety measure (legacy
flows count per network; configured methods share a five-order limit).
The list is paginated as the user scrolls. Users can remove pending or expired
checkouts from the list; the API marks them cancelled and retains their records.
Cancelled order amounts remain reserved until their original expiry so they
cannot be reassigned to another checkout. Warn users not to remove an order
after sending funds, because its checkout details are needed to verify and
credit that payment. History and recovery apply to legacy Polygon PoS Mainnet
and Amoy, Solana Mainnet-beta and Devnet, and configured crypto methods.

## Solana coin top-ups

The legacy Solana checkout endpoint supports native SOL. Custom methods in the
admin Wallet & Transactions tab can additionally configure native SOL or SPL
tokens with their mint and decimals. Configure the selected Solana cluster,
HTTPS RPC URL, and public receiving address; SPL requires an existing receiving
token account. Legacy `SOLANA_*` environment variables are used by the legacy
profile until an admin profile is saved. The server never needs the wallet's
private key. Checkout stays disabled unless a profile/method is enabled and its
settings are valid.

```text
SOLANA_ENABLED=0
SOLANA_NETWORK=mainnet-beta
SOLANA_RPC_URL=https://api.mainnet-beta.solana.com
SOLANA_RECEIVER_ADDRESS=YourBase58ReceivingAddress
COINGECKO_API_KEY=optional-demo-api-key
```

Native SOL checkout fetches a current SOL/USD quote from CoinGecko, stores the
rate on the order, and locks that amount for 15 minutes. The quote is cached
server-side briefly to respect public API limits. A missing, stale, or invalid
quote fails checkout rather than using a fallback price. The verifier requires
a finalized Solana transaction with the matching recipient, amount, and order
time window before crediting coins.

For safe testing, use a separate staging backend and database:

```text
SOLANA_ENABLED=1
SOLANA_NETWORK=devnet
SOLANA_RPC_URL=https://api.devnet.solana.com
SOLANA_RECEIVER_ADDRESS=YourDevnetReceivingAddress
```

Point a staging app build at the staging API (never the production API) with
`--dart-define=API_BASE_URL=https://staging.example.com/api`. Without this
override, the app continues to use the production API URL.

Solana Devnet legacy checkout enables native SOL top-ups. Custom Devnet SPL
methods must use test mints and a test receiving token account. Obtain test SOL
from the [Solana faucet](https://faucet.solana.com/). Testnet credits are
recorded as `sandbox_mock`. Never enable a testnet method on a production
database.

Party music playback is not implemented yet. The shop exposes profile frames
and avatars only; legacy Party-frame records are hidden and cannot be purchased
or equipped.

## Profile cosmetics shop

Opening the shop through `get-shop-items.php` installs any missing profile
frames and avatars in `shop_items`, including on an existing database. This
catalog update is additive and does not replace existing shop rows or
`user_items` ownership; no database reset or full SQL import is needed. Avatar
artwork is currently served by DiceBear, so those images require internet
access to that service.

Run the Party table additions in `../vamper_social.sql` when applying the schema;
the Party APIs also create the new tables for existing installations. Party
passwords are hashed on creation, and the password is never returned by the
party-list endpoint.

Android screen sharing requests the system capture permission and runs the
required foreground service. On iOS, LiveKit can capture the app itself; sharing
other apps requires configuring a ReplayKit Broadcast Upload Extension and a
shared App Group in the Xcode project.

## Virtual gifts

The authenticated `get-gifts.php` and `send-gift.php` endpoints initialize
the gift catalog, immutable transaction history, and notification storage for
existing installations. The catalog is seeded with starter emoji gifts and
prices in VPC coins. `send-gift.php` handles direct chat gifts; Party gifts use
the `send_gift` action in `party-room.php`. The server validates recipients,
loads prices from the catalog, locks the sender's balance, and records the
coin debit and delivery atomically. Request IDs prevent a retried request from
charging twice. Gift value is not credited to the recipient in this initial
version.

The authenticated `get-my-gifts.php` endpoint builds the recipient's collection
and recent-gift history directly from `gift_transactions`, the authoritative
gift ledger. No additional inventory table or SQL migration is required;
existing gift transactions are included automatically. Received gifts are
collectibles and cannot be redeemed or transferred for VPC coins.

In chat, the sender sees a gift celebration immediately after the gift API
confirms delivery. The recipient sees the matching celebration when message
polling detects the new gift; visual tiers scale with catalog coin value.

## Chat delivery and presence

The authenticated `chat-presence.php` endpoint records app heartbeats and
explicit offline transitions in the additive `user_presence` table, created on
first use. Flutter sends heartbeats while the app is foregrounded and marks the
user offline when it is backgrounded. A user is considered online only if the
last heartbeat is under 45 seconds old and their `settings_show_online_status`
setting is enabled; stale sessions therefore expire without a database reset.

Opening a conversation marks its incoming messages as read before returning
them. The sender's chat polling then receives the updated `is_read` state, which
drives the sent/seen check mark shown on outgoing messages.

Conversation themes are stored on each row in `conversations`, so one-to-one
chat themes are shared by both participants and isolated from other chats.
`update-conversation-theme.php` accepts an authenticated participant's theme
choice; `get-messages.php` and `get-conversations.php` return the saved theme.
The `chat_theme_id` column is added automatically for existing installations.

## Voice Match calls

Voice Match matchmaking uses the authenticated `voice-match-session.php`
endpoint. It pairs two active queue members with mutually compatible gender
preferences and issues room-scoped LiveKit tokens that can publish microphone
audio only. The Flutter call screen connects to the returned room, requests
microphone access, and uses authenticated heartbeats to detect the other
participant leaving. Voice Match queue/session tables are initialized on first
use; both participants need the LiveKit URL, API key, and API secret configured
for calls to connect.

## One-to-one chat calls

The authenticated `chat-call.php` endpoint supports audio and video calls
between users who have both sent a message in the same conversation. It handles
ringing, accept/decline, heartbeats, and ending calls; LiveKit tokens are issued
only after acceptance. Audio calls can publish microphone audio only, while
video calls can publish microphone audio and camera video. Android and iOS need
microphone and camera permissions enabled for the respective call features.
Incoming calls are currently checked while the recipient has the matching chat
open in the foreground; background notifications and calls from other screens
are not implemented yet.
