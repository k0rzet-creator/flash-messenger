<div align="center">

# FLASH MESSENGER

**Simple. Fast. Reliable.**

An open-source messenger with its own servers and clients.  
No ads. No tracking. Just you and your contacts.

**Release 1.0** — the first stable version after six months of development. There is still a lot ahead.

<br>

[![License: MPL 2.0](https://img.shields.io/badge/License-MPL%202.0-brightgreen.svg?style=for-the-badge)](./LICENSE)
[![Node.js](https://img.shields.io/badge/Node.js-20+-ff2d6f?style=for-the-badge&logo=node.js&logoColor=white)](https://nodejs.org)
[![Electron](https://img.shields.io/badge/Electron-32+-ff2d6f?style=for-the-badge&logo=electron&logoColor=white)](https://electronjs.org)
[![Flutter](https://img.shields.io/badge/Flutter-3.0+-ff2d6f?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Version](https://img.shields.io/badge/Version-1.0-ff2d6f?style=for-the-badge)](../../releases)

</div>

---

## About the project

**Flash Messenger** is a fully open-source messenger that solves the main problem of modern platforms: the lack of privacy and full control over your data.

There are no corporations reading your messages. No algorithms tracking your interests. Just code, a server, and you.

> **We don't sell your data and don't show ads.** Message text is encrypted on your device, but chat keys are stored on the server — so a self-hosted server is the only way to keep full control. See the privacy policy for details.

---

## Features

<table>
<tr>
<td width="50%">

### Security
- **AES-256-GCM** encryption
- Server connection password
- JWT authorization
- No telemetry
- **End-to-End Encryption** (in progress)

</td>
<td width="50%">

### Freedom
- Your own servers
- Your own clients
- Open source
- Full control over data

</td>
</tr>
<tr>
<td width="50%">

### Architecture
- Real-time delivery (WebSocket)
- Minimal dependencies
- SQLite local storage
- **Push-notifications** (Firebase FCM + Web Push)
- **WebRTC Audio & Video Calls** with automatic ICE restart

</td>
<td width="50%">

### Cross-platform
- Windows client (Electron)
- Web version (PWA)
- Android (Flutter)
- **Stickers & Sticker Packs**
- **Files & Media Gallery**
- **Group Chats & Channels**
- **Read receipts & replies**
- **Global search** (chats, people, groups, channels)
- **Session manager** — view and revoke devices

</td>
</tr>
<tr>
<td width="50%">

### Communication
- **Voice messages** with waveform playback
- **Squircle video notes** (rounded-square, not circles)
- **Typing indicator** with live dots
- **"Saved messages"** chat for links, files and notes
- **Name styles** — gradient names visible to everyone
- **Custom status** (local-only)
- **Custom wallpapers** on Android

</td>
<td width="50%">

### Personality
- 12 gradient name styles
- Accent colors and themes
- Minimal monochrome first-launch splash
- Small easter eggs
- Native notifications on Android, Windows and Web
- In-chat media viewer

</td>
</tr>
</table>

---

## Project structure

```text
flash-messenger/
├── server/                  # Server (Node.js)
│   ├── server.js
│   ├── privacy.json         # Server privacy policy (shown at /privacy)
│   ├── server.json.example  # Config template
│   └── public/              # Static files (web client, landing)
│       ├── index.html
│       ├── download.html
│       ├── web.html
│       ├── app.js
│       └── ...
│
├── windows/                 # Windows client (Electron)
│   ├── main.js
│   ├── preload.js
│   ├── titlebar.html
│   └── ...
│
├── android/                 # Android client (Flutter)
│   ├── pubspec.yaml
│   └── lib/                 # Flutter source code
│
└── README.md
```

---

## Deploy the server

<details>
<summary><b>Windows</b></summary>

1. **Install Node.js**  
   Download the LTS version from [nodejs.org](https://nodejs.org).

2. **Configure**  
   ```cmd
   cd server
   ```
   Rename `server.json.example` to `server.json` and fill in `password`, `jwt_secret`, `connect_secret`.

3. **Install & run**  
   ```cmd
   npm install
   node server.js
   ```
</details>

<details>
<summary><b>Linux / macOS</b></summary>

1. **Install Node.js**  
   ```bash
   # Ubuntu / Debian
   curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -
   sudo apt install -y nodejs

   # macOS
   brew install node
   ```

2. **Configure**  
   ```bash
   cd server
   cp server.json.example server.json
   nano server.json # or open -e server.json on macOS
   ```

3. **Install & run**  
   ```bash
   npm install
   node server.js
   ```
</details>

---

## Public server

The official Flash server is running at:

- **Web client:** [https://flash-msg.site/web.html](https://flash-msg.site/web.html)
- **Landing page:** [https://flash-msg.site](https://flash-msg.site)

---

## Windows & Android Clients

Download the latest `.exe` (Windows) or `.apk` (Android) from [Releases](../../releases) or from the official website.

---

## Privacy policy

Every server serves its own privacy policy — the client shows the policy of the server you are connected to, not a hardcoded page:

- `GET /privacy` — human-readable Russian page rendered from `server/privacy.json`
- `GET /api/privacy` — the same policy as JSON (used by the Android app and web client)
- `GET /api/server-info` — includes `privacy_url`

A server owner can override `operator`, `contact`, `intro` or the whole `sections` list via the `privacy` block in `server.json`. `FLASH_PRIVACY=/path/to/privacy.json` points to a custom policy file.

---

## Roadmap

- [x] Node.js server
- [x] AES-256-GCM encryption
- [x] Electron Windows client
- [x] Multi-server system
- [x] Read receipts & replies
- [x] Desktop & Mobile notifications (FCM + Web Push)
- [x] Web version (PWA)
- [x] Stickers & Sticker Packs
- [x] Files, Media & Gallery Viewer
- [x] Group chats and channels (roles, permissions, invites)
- [x] Voice calls (WebRTC)
- [x] Android client (Flutter)
- [x] Voice messages
- [x] Video notes (squircle)
- [x] Typing indicator
- [x] Saved messages chat
- [x] Name styles and custom status
- [x] Custom Android wallpapers
- [x] Animated first-launch splash
- [x] Video calls (WebRTC)
- [x] Session manager (view and revoke devices)
- [x] Global search (chats, people, groups, channels)
- [x] Server privacy policy page and API
- [ ] Linux / macOS clients
- [ ] E2EE (Signal Protocol)

---

## Links

- **Website:** [flash-msg.site](https://flash-msg.site)
- **Telegram channel:** [@flash_messenger](https://t.me/flash_messenger)
- **MAX channel:** Flash on MAX
- **Developer:** [@k0rz3t](https://t.me/k0rz3t)

---

## License

This project is distributed under the **Mozilla Public License 2.0 (MPL-2.0)**.
See [LICENSE](./LICENSE) for details.
</div>
