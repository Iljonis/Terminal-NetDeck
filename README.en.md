<p align="center">
  <img src="docs/capturas/logo.png" width="128" height="128" alt="Terminal NetDeck logo">
</p>

<h1 align="center">Terminal NetDeck</h1>

<p align="center">
  <strong>The SSH client for macOS and Windows built for network engineers.</strong><br>
  SSH, Telnet, SFTP/FTP and serial console in one native app, free and open source.
</p>

<p align="center"><a href="README.md">Español</a> · <strong>English</strong></p>

<p align="center">
  <a href="https://github.com/Iljonis/Terminal-NetDeck/releases/latest"><img alt="Download for macOS" src="https://img.shields.io/badge/macOS-Terminal--NetDeck.dmg-ff2e88?style=for-the-badge&logo=apple&logoColor=white"></a>
  <a href="https://github.com/Iljonis/Terminal-NetDeck/releases/latest"><img alt="Download for Windows" src="https://img.shields.io/badge/Windows-Setup.exe-0078D4?style=for-the-badge&logo=windows&logoColor=white"></a>
</p>

<p align="center">
  <a href="https://github.com/Iljonis/Terminal-NetDeck/releases/latest"><img alt="version" src="https://img.shields.io/github/v/release/Iljonis/Terminal-NetDeck?style=flat-square&label=version&color=ff2e88&labelColor=1b1b2f"></a>
  <a href="https://github.com/Iljonis/Terminal-NetDeck/releases"><img alt="downloads" src="https://img.shields.io/github/downloads/Iljonis/Terminal-NetDeck/total?style=flat-square&label=downloads&color=ff2e88&labelColor=1b1b2f"></a>
  <a href="https://github.com/Iljonis/Terminal-NetDeck/actions/workflows/tests.yml"><img alt="Tests" src="https://img.shields.io/github/actions/workflow/status/Iljonis/Terminal-NetDeck/tests.yml?branch=main&style=flat-square&label=tests&labelColor=1b1b2f"></a>
  <a href="LICENSE"><img alt="license: MIT" src="https://img.shields.io/badge/license-MIT-ff2e88?style=flat-square&labelColor=1b1b2f"></a>
</p>

<p align="center">
  <a href="#features">Features</a> · <a href="#installation">Installation</a> · <a href="#comparison">Comparison</a> ·
  <a href="docs/guide.en.md">Guide</a> · <a href="docs/guide.en.md#faq">FAQ</a> · <a href="CHANGELOG.md">Changelog</a>
</p>

![Terminal NetDeck with the Liquid Glass theme: router and switch sessions in folders, a hop through the bastion and Cisco router output highlighted in colour](docs/capturas/portada-liquid-glass-en.png)

## Why Terminal NetDeck

Running a network means opening twenty sessions behind a jump host, typing the same password again and again, and
pasting configs while dreading a `reload`. Terminal NetDeck brings all of that into one app built around one idea:
**it should never play a trick on you.**

- **Your sessions are yours.** They are kept in `ssh_config` format: `ssh core-01` works from any other terminal.
- **Every password in its place.** It lives in the Keychain (or Windows Credential Manager) and is only typed
  automatically for the user and the device that really ask for it.
- **It asks before breaking things.** A `reload` or `write erase` needs confirming before it is pasted or sent to ten devices.

## Features

| Feature | What it does |
|---|---|
| 🔐 **Named passwords** | Assigned to sessions, groups or buttons. If the default one fails, it isn't typed automatically again for 15 minutes, so your Active Directory account doesn't get locked. |
| 🛡️ **Jump hosts and tunnels** | Chained `ProxyJump` over a single connection to the bastion, plus local, remote and SOCKS tunnels. |
| ⚡ **MultiExec and safe paste** | Type into several sessions at once. Paste line by line, waiting for the prompt, and stop on errors. |
| 📂 **Two-pane SFTP and FTP** | Next to the terminal, with MD5-checked copies, remote editing and server-to-server transfers. |
| 🌈 **Network highlighting** | Cisco, Juniper, Huawei, Nokia and Linux: interfaces, BGP, dBm, errors and syslog in colour. |
| 🔌 **Serial console and Telnet** | With speed, parity and BREAK, as well as a local shell. |
| 🧰 **Buttons, macros and lists** | Commands with placeholders and F1–F12 keys, macro recording and one command on many devices. |
| 🎨 **86 themes** | Contrast-tested, with CRT and LCD filters and your own colours. |
| 📥 **Import** | From SecureCRT, MobaXterm, PuTTY, electerm, CSV or another `ssh_config`. |

<p align="center">
  <img src="docs/capturas/multiexec.png" width="49%" alt="MultiExec: split view with three SSH sessions to switches, two in the group and one excluded">
  <img src="docs/capturas/revisar-pegado.png" width="49%" alt="Review before pasting: five configuration lines with a reload flagged as a dangerous command">
</p>
<p align="center">
  <img src="docs/capturas/neon-glass.png" width="49%" alt="Neon Glass theme «Neón Tokio» over highlighted router output">
  <img src="docs/capturas/windows-portada.png" width="49%" alt="Terminal NetDeck on Windows 11 with the Liquid Glass theme">
</p>

Every feature, in detail and with more screenshots, is in the **[guide](docs/guide.en.md)**.

## New in 1.2.5

- **On Windows, this one has to be installed by hand:** if you use the installed version, download the `…-Setup.exe` and
  run it over the current one; you lose nothing. The updater required a paid signature the app does not have, so it
  turned every version down. That is fixed: from 1.2.5 on it updates itself. The portable version updates as usual.
- **The Windows app, like the Mac one:** the menu bar, Settings, sessions, passwords, tunnels, macros, themes and the
  setup assistant have the same screens, in the same place. It opens on a start page to connect or reopen your last tabs.
- **SFTP and FTP inside the Windows window:** in their own tab or next to the terminal, with “Send to…”, drag and drop and
  a card to compare MD5 sums.
- **Clearer connections on Windows:** if a session drops, Enter reconnects and Esc closes. Every tab shows its state, and
  the app warns you before closing with open connections or when a device's key has changed.
- **The Windows terminal:** a right-click menu, the mouse in vim, tmux and mc, and “Paste” sends the whole text after you
  review it. To go line by line, use “Safe Paste…”.
- **One click connects:** the sessions in the list open with a single click instead of two. On the Mac it works the first
  time even with the app behind another window.
- **Every saved password keeps its usual username:** picking it on a device without a username fills it in. What you had
  set up is kept.
- **Double click selects what you expect:** a whole IP address, interface, MAC address or path. The separators can be
  changed in Settings → Terminal.
- **Fixes:** “Add the new built-in ones” no longer freezes Settings on the Mac, tunnels notice that their ssh has ended,
  and renaming over FTP, uploading or copying no longer replaces another file without warning.
- **Security on Windows:** when you copy a folder to the local panel or edit a file, a malicious server can no longer
  write outside the folder you chose.
- **Website** in Spanish and English: [iljonis.github.io/Terminal-NetDeck/en](https://iljonis.github.io/Terminal-NetDeck/en/).

Earlier releases are in the [CHANGELOG](CHANGELOG.md).

## Installation

Current version: **[v1.2.5](https://github.com/Iljonis/Terminal-NetDeck/releases/tag/v1.2.5)**

### macOS

Requires macOS 15 or later on Apple silicon.

1. Download [`Terminal-NetDeck.dmg`](https://github.com/Iljonis/Terminal-NetDeck/releases/latest) and drag the app to **Applications**.
2. Allow it once, because it isn't notarized by Apple. Open it and go to **System Settings → Privacy & Security →
   Open Anyway**, or run this command:

   ```bash
   sudo xattr -cr "/Applications/Terminal NetDeck.app"
   ```

3. Open it: the setup assistant configures sessions, theme, passwords and highlighting.

### Windows

Requires 64-bit (x64) Windows 10 (2004) or Windows 11. The [latest release](https://github.com/Iljonis/Terminal-NetDeck/releases/latest) has:

- **`…-Setup.exe`**, the recommended installer, and an **`.msi`** for managed deployments.
- **`…-portable-x64.zip`**, which needs no installation and no administrator rights.

They carry everything they need. They aren't signed yet, so SmartScreen warns when you open them. More in the
[Windows guide](windows/README.md) (in Spanish).

### From source

With macOS 15.6 or later and Swift 6.2:

```bash
git clone https://github.com/Iljonis/Terminal-NetDeck.git
cd Terminal-NetDeck
./install.sh
```

The app tells you when there is a new version and only installs it if you click **Update Now**.

## Comparison

| | Terminal NetDeck | SecureCRT | MobaXterm | iTerm2 | Royal TSX |
|---|:-:|:-:|:-:|:-:|:-:|
| Platforms | macOS and Windows | macOS, Windows, Linux | Windows | macOS | macOS (Royal TS on Windows) |
| Price | Free | Paid | Free (Home) and paid (Pro) | Free | Free with limits and paid |
| Open source | ✅ MIT | ❌ | ❌ | ✅ GPL | ❌ |
| Session manager with folders | ✅ | ✅ | ✅ | ➖ profiles | ✅ |
| Sessions in your standard `ssh_config` | ✅ | ❌ own format | ❌ own format | ➖ doesn't store sessions | ❌ own format |
| Jump hosts and bastions | ✅ `ProxyJump` | ✅ | ✅ | ➖ with `ssh -J` | ✅ |
| SSH and Telnet | ✅ | ✅ | ✅ | ➖ from the shell | ✅ |
| Serial console | ✅ | ✅ | ✅ | ➖ with `screen` or `cu` | ? |
| Graphical SFTP browser | ✅ SFTP and FTP | ➖ with SecureFX, separate | ✅ | ❌ | ✅ |
| Type into several sessions at once | ✅ MultiExec | ✅ | ✅ MultiExec | ✅ | ? |
| Passwords in the macOS Keychain | ✅ | ? | — | ✅ | ? |
| Network output highlighting out of the box | ✅ | ➖ keywords by hand | ? | ➖ regex triggers | ? |
| Scripting | ➖ macros and buttons | ✅ Python, VBScript… | ➖ macros | ✅ Python API | ➖ tasks |
| Remote desktop (RDP, VNC) | ❌ | ➖ RDP, on Windows only | ✅ | ❌ | ✅ |

✅ included · ➖ partly or another way · ❌ not included · — not applicable · ? not checked

Based on what each product publishes, as of November 2026, without testing every version. If something is wrong or
has changed, [open an issue](https://github.com/Iljonis/Terminal-NetDeck/issues) and we'll fix it.

## Documentation

| Document | Contents |
|---|---|
| [Full guide](docs/guide.en.md) | Features, [getting started](docs/guide.en.md#getting-started), [shortcuts](docs/guide.en.md#keyboard-shortcuts) and [FAQ](docs/guide.en.md#faq) |
| [Windows guide](windows/README.md) | Installation, shortcuts, importing and building (in Spanish) |
| [Security and privacy](docs/guide.en.md#security-and-privacy) | What the app does with your passwords and files; it sends no usage data |
| [Changelog](CHANGELOG.md) | Every release |

## Roadmap

- [ ] Code signing for the Windows installer, so SmartScreen stops warning.

Missing something? [Suggest a feature](https://github.com/Iljonis/Terminal-NetDeck/issues/new/choose).

## Contributing

- **Bugs and requests:** [open an issue](https://github.com/Iljonis/Terminal-NetDeck/issues/new/choose), never with real data
  (use `192.0.2.x`, `tu.usuario` or `core-01`).
- **Code:** read [CONTRIBUTING.md](CONTRIBUTING.md), the [Code of Conduct](CODE_OF_CONDUCT.md) and the
  [module map](docs/guide.en.md#for-developers).
- **Security issues:** privately, as explained in [SECURITY.md](SECURITY.md).

Does it save you time day to day? A ⭐ helps other network engineers find it.

## License

[MIT](LICENSE) © 2026 Jonay / Iljonis. Built with Swift 6.2, SwiftUI, WinUI 3 and [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).
Dependency licences and colour-palette attributions are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), which
also ships inside the app.

<details>
<summary>Trademarks</summary>

Cisco, Oracle, Juniper, Huawei, Nokia, DIGI, Ubuntu, Apple, macOS, Liquid Glass, Microsoft, Windows, SecureCRT,
SecureFX, MobaXterm, iTerm2, Royal TS, Royal TSX, PuTTY, IBM, Commodore, Amiga and every other company, product, work
or palette name mentioned in this project are trademarks of their respective owners. They are cited only to describe colour
combinations, compatibility (for example, "inspired by", "style" or "import from") or to compare them. Terminal
NetDeck is an independent project: it is not affiliated with, sponsored or endorsed by any of them, and it includes
none of their logos or official assets.

</details>
