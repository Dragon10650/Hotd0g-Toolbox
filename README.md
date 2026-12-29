**en** | [ru](README-RU.md)

<div>
  <img src="Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" alt="App Icon" width="120">
</div>

# Hotd0g Toolbox

An iOS utility built on top of the `lostfnm/hotd0g` PoC for sandbox exploration, container filesystem access, backups, Tendies management, passcode themes, screen resolution adjustments, and diagnostics on supported iOS builds.

> **Important:** This project is intended strictly for research, debugging, and use on your own devices. The author is not responsible for data loss, app crashes, or system damage caused by using this utility.

---

## Table of Contents

- [Compatibility](#compatibility)
- [Features](#features)
- [Architecture and How It Works](#architecture-and-how-it-works)
- [Authors](#authors)
- [License](#license)

---

## Compatibility

- **Tested on:** `iPhone 13 Pro Max`, iOS `27.0.0 Beta 4` (build `24A5390f`).

  *(Sandbox behavior and grant path availability may differ on other iOS versions and devices.)*
- **Supported iOS:** iOS 15–27.3 (as claimed by the exploit author).
- **Minimum installation requirements:** iOS 15, sideloading support, or signing with your own certificate.

---

## Features

### File Manager
- Read/write access for restricted directories:
  - `/private/var/mobile/Containers`
  - `/private/var/mobile/Media`
  - `/private/var/mobile/Library`
- Browse directories and files inside granted containers.
- View, back up, export, copy paths, duplicate, move, edit, and delete accessible files via the context menu.
  > **Note:** Some directories, such as `/private/var/mobile/Library` or `/private/var/mobile/Containers`, may take longer to open because standard methods (`hd_grant`, `hd_photos_grant`) cannot open them and the app falls back to `hd_fid_grant`, which takes noticeably longer to finish.

### App Data Management
- Automatic permission requests with `requireWritable: true`.
- View container counts.
- Browse each app folder, inspect files inside it, and edit them.
- Check access for each container and re-request grants if denied.

### Backups
- Back up files to `Documents` (`saveBackupToDocuments`) with `originalPath` binding to preserve backup manifest integrity.

### Diagnostics
- Manual engine initialization, file access checks, and permission requests.
- Export diagnostic logs to inspect sandbox tokens, permission flags, and grant cascade stages on device.

---

## Architecture and How It Works

1. When accessing a container from `FileManagerBrowserViewController` or `AppDataManagerViewController`, auto-grant logic runs with `requireWritable: true`.
2. The engine tries three access strategies in sequence:
   - **`bookmark` (`hd_grant`)** — primary acquisition via a saved bookmark/token.
   - **`photosProvider` (`hd_photos_grant`)** — fallback provider if the first stage does not yield required permissions.
   - **`fileID` (`hd_fid_grant`)** — final fallback keyed by file or directory identifier.
3. The `forceBypassCache` flag bypasses stale grant caches on retries.

---

## Authors

- Dragon10650 — creator and developer of `Hotd0g Toolbox`.
- lostfnm — creator of the `hotd0g` exploit.

## License

This project is licensed under the GNU General Public License v3.0 — see [LICENSE](LICENSE).

Details about dependency authors and licenses can be found in [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt).
