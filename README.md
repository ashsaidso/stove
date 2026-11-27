<p align="center"><img src="assets/icon.png" width="128" alt="Stove icon"></p>

<h1 align="center">Stove</h1>
<p align="center"><b>A Mac menu bar app that shows all your Claude Code sessions in one place.</b><br>
See what's running, what needs you, and jump to any session in one click.</p>

<p align="center"><a href="https://github.com/ashsaidso/stove/releases/latest"><b>⬇︎ Download Stove for Mac</b></a></p>

---

I keep several Claude sessions going at the same time: one on a client project, one making a video, one fixing a site, one I asked a quick question in and forgot. I kept losing time hunting through the list: which one finished, which one is waiting on me, where was I on that project?

So I built Stove with Claude. Click the icon in your menu bar and everything is there:

- **Cooking now**: every session Claude is working on right now, live (including background work).
- **Latest**: your newest sessions, each tagged with its project. Show 5, 10, 15, 20 or 30.
- **Projects**: every project, open it to see all of its sessions.
- **Search**: find any session or project instantly.
- **Needs you**: sessions waiting on your answer are tagged.
- **Favorites**: heart a session or a whole project to keep it on top.

Click any session to open it in the Claude app.

<p align="center">
  <img src="assets/panel.png" width="260" alt="Cooking now and Latest">
  <img src="assets/projects.png" width="260" alt="Projects">
  <img src="assets/favorites.png" width="260" alt="Favorites">
</p>
<p align="center"><sub>Screenshots use made-up demo projects.</sub></p>

## Install

1. [Download the latest `Stove-x.x.dmg`](https://github.com/ashsaidso/stove/releases/latest) and open it.
2. Drag **Stove** into **Applications**.
3. Open Stove. A small icon appears in your menu bar (top right).

**The first time**, macOS will say it can't check Stove for malware. Stove is a free app shared directly, not from the App Store, and isn't notarized by Apple yet. To open it:

1. Click **Done** on that message.
2. Open **System Settings › Privacy & Security**.
3. Scroll down to **Security** and click **Open Anyway** next to Stove.
4. Confirm with your password or Touch ID, then click **Open Anyway** again.

You only do this once.

## Requirements

- macOS 14 (Sonoma) or newer, Apple Silicon or Intel.
- The Claude desktop app with Claude Code sessions in it.

## Privacy

Stove only reads what the Claude app already saves on your Mac. It never sends anything anywhere, never changes your chats, and keeps your favorites in its own small file on your Mac.

## Build from source

Requires Xcode 16 or newer.

```sh
git clone https://github.com/ashsaidso/stove.git
cd stove
scripts/build.sh          # builds build/Stove.app and opens it
scripts/build.sh --demo   # runs with made-up chats instead of yours
scripts/release.sh        # universal app + dist/Stove-<version>.dmg
```

A few flags help while working on it:

- `--list` prints recent chats and why each does or doesn't count as working.
- `--shots <folder>` opens the panel once and saves screenshots.
- `--measure` times a refresh.

### How it works

| File | What it does |
| --- | --- |
| `ChatReader.swift` | Reads the Claude app's chat records and Claude Code transcripts. Read-only. |
| `PanelView.swift` | The panel: search, Cooking now, Favorites, Latest, Projects. |
| `Rows.swift` | The rows and cards, including the hover heart. |
| `Motion.swift` | Favorite animations. |
| `Favorites.swift` | Favorites, saved in `~/Library/Application Support/Stove`. |
| `BarApp.swift` | The menu bar item and app lifecycle. |

A chat counts as **working** while its turn is open, or while agents or background commands it started are still running. Anything with no activity for 15 minutes counts as stopped.

## Contributing

Issues and pull requests are welcome. Keep changes small and focused, match the existing style, and check the panel with `scripts/build.sh --demo` before opening a PR.

## License

[MIT](LICENSE)

---

<sub>Stove is an independent side project made with Claude. It is not made by or affiliated with Anthropic.</sub>
