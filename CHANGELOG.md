# Changelog

All notable changes to Terminal NetDeck are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). Downloads are on the
[Releases page](https://github.com/Iljonis/Terminal-NetDeck/releases).

> **En castellano:** este es el historial de cambios de cada versión. Las novedades de la versión actual están
> también, en castellano, al principio del [README](README.md). Cada versión enlaza a sus cambios en GitHub.

## [Unreleased]

## [1.2.6] - 2026-12-29

### Added

- A logo per session (router, switch, firewall, OLT, server… 29 in all), picked in the session manager and shown in the
  session list, the start page and the quick-connect menu. Without one, the connection type sets it. It is saved as
  `# @logo` in the sessions file and travels in the JSON export.

### Fixed

- Two sessions with the same username and different passwords no longer overwrite each other's. If the password you type
  replaces one that other sessions also use, the app asks: press Enter and it is saved only for that session, or change it
  in all of them. A new password without a name no longer takes the name of an existing one. Everything you had saved is
  still used.
- When you accept the offer to save the password you have just typed, the session now uses it, even if it already had
  another one. Before, it kept the old one, which didn't work.
- Mac: closing a tab or an SFTP panel while it was listing a folder could close the whole app.
- Mac: with both panes of the SFTP/FTP explorer open, a narrow window or a split view cut off its sides, even more with a
  copy running or while asking for the FTP password. The two panes now share the width there is, as on Windows, and the
  buttons that don't fit move into “⋯”.
- Mac: in the explorer, the column titles line up with the files again when the scroll bar is always visible.
- In a very narrow explorer pane, the Size column goes away before the file names are cut down to “s…fg”, and the ✕ that
  cancels a copy always stays in view.
- Cancelling a session's password prompt (Esc or “Cancel”) now ends the connection at once. It used to come back up to
  three times, and the device was sent an empty password each time.
- Windows: in the terminal, the 256 colors now come from the theme, as on the Mac. With a light or strongly tinted theme
  they used to look different (SwiftTerm 1.99.6, the same version as the Mac).
- Windows: in the terminal, bold text in one of the eight basic colors now uses the bright one, and dim, struck-through and
  hidden text now look as on the Mac.
- Windows: in the terminal, every character now sits in its own cell, as on the Mac. A line with bold text no longer drifts
  away from its background, the selection and the cursor; `->` or `!=` are no longer drawn as a single sign; and ⚠ takes the
  color of the text instead of showing as a yellow emoji.
- Windows: in the terminal, blinking text blinks, and double, curly, dotted, dashed and colored underlines look as on the Mac.
- Safe paste, with a custom prompt that accepts anything (`.*`): on a very busy computer, half of “Verification code:” could
  pass for the device's prompt, and the next line was sent there.

## [1.2.5] - 2026-12-23

> **Windows, installed version: this one has to be installed by hand.** Download the `…-Setup.exe` and run it over the
> current one; your sessions, passwords and settings are kept. The updater you have now cannot install it. From 1.2.5 on,
> the app updates itself again. The portable version updates as usual.

### Added

- Windows: a menu bar inside the window, with the same menus as on the Mac. When a session drops, Enter reconnects and Esc
  closes the tab, and the app asks what to do if a device's key has changed.
- Settings → Terminal → Mouse: choose the characters that end a word on double click. By default an IP or IPv6 address, an
  interface, a MAC address or a path is selected whole, and dragging afterwards goes on word by word.
- Website in Spanish and English: <https://iljonis.github.io/Terminal-NetDeck/>.
- Windows: a start page with quick connect, your sessions and “Reopen”; a warning before closing with open connections;
  a right-click menu in the terminal; the mouse in vim, tmux and mc; the state of each tab at a glance; and a password
  panel over the terminal.
- Windows: session groups can be renamed, removed and exported, and can have their own password.
- Windows: “Send to…”, drag and drop and an MD5 card in the SFTP/FTP explorer. The full list is in the
  [Windows changelog](windows/CHANGELOG.md).

### Changed

- A single click on a saved session now connects (it used to take a double click).
- macOS: saved passwords now keep their usual username. The default one is configured on the password itself (the
  separate “exact username” box is gone, your setting is kept), and picking a password on a device without a username
  fills it in. A password picked on a device with another username still works for that user.
- Highlighting keeps up with heavy output: a repeated line is only worked out once, and in a very long, fast dump the
  colors pause until the output slows down.
- Windows: the SFTP/FTP explorer now lives inside the window, in its own tab or next to the terminal, and the panels
  are the Mac ones, in the same place: Settings, sessions, passwords, lists, buttons, macros, tunnels, workspaces, log
  search and the setup assistant.
- macOS: Settings → Buttons asks before losing your changes and does not accept a button without a name, and “Edit…” on
  the button bar opens that button.
- Windows: “Paste” sends the whole text after the review, as on the Mac and as Settings said; “Safe Paste…” goes line by
  line.
- Dependencies: swift-crypto 5.4.0 (Windows; BoringSSL updated) and SwiftTerm 1.99.6 (macOS; fixes a crash when
  looking up a link).

### Removed

- Windows: the “Send to all (MultiExec)” panel and menu, which the Mac does not have. MultiExec itself works as before.

### Fixed

- Windows: the installed version could not update itself: it said “the installer is not signed”, because it required a
  paid Windows signature that the project does not have. It now checks the published sha256, as the Mac does, and still
  rejects an installer whose signature is broken. Windows will keep showing “Unknown publisher”.
- Renaming over FTP no longer replaces, without warning, another file that already has that name.
- Uploading, or copying from one explorer to another, now asks before replacing a file that appeared after the folder was
  read. It only checked the list on screen.
- SFTP/FTP explorer: while something is being copied, it no longer takes you back to the previous folder or selection, and
  a dropped connection shows as dropped.
- Windows: deleting from a network or USB drive, which has no Recycle Bin, now warns that the file is gone for good.
- macOS: with a theme that brings its own interface font, the one chosen in Settings → Fonts was not used.
- macOS: a new tunnel or macro you have not touched no longer asks whether to save it.
- Windows: the saved password was not typed when the `ssh` or `telnet` came from a macro, a button, a paste or MultiExec.
- Windows: the macro recorder lost the lines edited with the arrow keys or completed with Tab.
- macOS: with the app behind another one, a click on a saved session, a folder, a theme or a switch only brought the
  window forward and had to be repeated. It now works the first time, like the app's buttons and tabs, and the window
  can be dragged by its top bar without clicking on it first.
- macOS: under load, the app could miss that an ssh tunnel process had ended, leaving the tunnel starting or active,
  or failing with “ssh -G did not respond within 10 s”.
- macOS: in the console of an SFTP tab, `get` saves to your home folder. It used to start in `/`, where the download
  could not be written.
- Highlighting no longer paints the Spanish word “los” red: `LOS` and `LOF` (loss of signal and of frame) only count in
  capitals.
- macOS: Settings → Highlighting could freeze the app after “Add the new built-in ones”. The color preview is no longer
  selectable text, which is where it got stuck redrawing.
- Windows: a tab did not notice that its process had ended (typing `exit`, or ssh dropping). A tunnel whose ssh had
  died could stay as running while its ProxyCommand was still alive; stopping a tunnel now also ends the ProxyCommand.
- Windows: recent sessions and favorites were not saved if your sessions were only in `~/.ssh/config` and you had never
  saved one in the app.
- Windows: opening the same session twice within the same second (from a workspace, for example) left the second one
  without a log.
- macOS: when the password window had something to tell you, such as a rejected password, it showed raw color codes
  (`[38;5;204m`) around the text.
- A tunnel now tells you whether the password you typed for it was saved, like the SFTP explorer does.
- Windows: a running tunnel kept the black console window of ssh open on top of the app, and asked for the password
  there. As on the Mac, nothing opens now: saved passwords go in on their own, and if one is missing the app asks for it
  in its own window.
- Windows: the SFTP explorer stayed connecting forever if it needed a password that was not saved, because ssh asked for
  it in a console nobody could see. It now asks in a window.
- Windows: the password questions were always in the language of Windows, even if you had chosen the other one in
  Settings.
- Windows: in many themes the selected row of a panel (Settings, tunnels, lists, macros…) could not be read while the
  mouse was over it: dark text on a dark background.
- Windows: the spell checker no longer underlines in red the usernames, hosts and commands you type.
- Windows: a click on a tab, a session, a pane header or a tunnel was lost if another connection ended while the mouse
  button was down.
- Windows: “Copy line” and “Copy path” never showed up in the log search.

### Security

- Windows: a malicious server could write outside the folder you chose, by using names such as `..\..\x`, when you copied
  a folder to the local panel or edited a file. The copy now stops and says which name is not valid.
- Windows: with the graphic view of an SFTP tab in front, “Paste” no longer reaches the sftp console behind it.
- Exported CSV files no longer have cells that Excel would run as formulas.

## [1.2.4] - 2026-12-21

### Added

- NyaTerm themes (`.json`) can be imported from Settings → Themes, on macOS and Windows.
- New theme «4Cayetanus» (Subdued): warm black with GitHub’s blues.
- Command buttons can have their own color (Settings → Buttons → Color), saved in `botones.txt` as `[#rrggbb]`.
- Highlighting tells logical interfaces (aggregates, loopbacks, tunnels, IRB/SVI, bridges) from physical ones by
  color. If you use your own rules, add it with “Add the new built-in ones”.

### Changed

- The color editors say what each color is for: what it paints in the app, the standard name of each ANSI color and
  which highlighting rules use each slot.

## [1.2.3] - 2026-12-17

### Changed

- Plainer texts for first-time users, on macOS and Windows: a “How it works” step in the setup assistant, advanced
  session options folded away, and clearer password settings and toolbar hints.
- Windows: the first-run assistant now takes the whole window instead of showing as a card over the terminal.
- A credential form now says what is missing to save, and offers to use a new one as the default.

### Fixed

- Windows: with many tabs open, the selected one could stay out of sight on the right; the tab strip now scrolls to it.
- Windows: the default credential was never typed because «Exact user» started out empty. It now starts with your
  user name, as on the Mac, and Settings warns when it is missing.
- Windows: the paste review showed only the first line the first time it opened, hiding the rest (dangerous commands
  included). The session editor keeps its Save buttons in view.

## [1.2.2] - 2026-12-15

### Added

- Windows: the portable version updates itself. It downloads the new `.zip`, checks its sha256 and, on «Update now»,
  replaces the app's own files; your data folder and anything else you keep in that folder stay where they are.
- Windows: the button editor and the button bar work like the Mac ones, buttons and categories can be dragged to
  reorder them, the shortcut key is picked from a list and the {{placeholders}} panel suggests values.
- Windows: when ssh cannot agree on algorithms with an old device, the app offers to turn on «Old device» for that
  session and reconnect.
- Mac and Windows: a button shows the sessions file in Finder or Explorer, even when its folder is hidden, and Linux
  example buttons come with the default set.

### Changed

- Mac: short, quiet motion where it helps and none where it would get in the way. Password prompts and the status
  notice slide in from their corner, the button bar and toolbar icons respond when pressed, a dragged tab or button
  lifts and settles, the split-view divider shows a resize cursor and lights up, and «⬆ update» / «🔒 unlock» fade
  into the status bar. Terminal output, tab switching and panel widths are never animated. Everything respects
  macOS «Reduce motion» (fades only, no movement). Windows to follow.
- Mac and Windows: the scrollback default is 5,000 lines, up to 50,000, with a warning above 10,000. The highlighting
  rule sources have clearer names and an explanation under the picker.
- Windows: «Copy on select» and «Paste on right click» are on by default, the ● REC badge moves to the status bar,
  the neon glow is as wide as on the Mac and the setup assistant keeps Back / Next in view and asks where to save
  session logs.
- SwiftTerm 1.99.5 on the Mac and swift-crypto 5.2.0 on Windows.

### Fixed

- Windows: the chosen font applies to the terminal and the interface, and a selection stays put while you scroll or
  new output arrives.
- Split view with two SFTP explorers: each pane drops the Permissions and Owner columns (and Modified, if it still does
  not fit) instead of squeezing the name down to «s…fg». The same rule applies to the single explorer and to the
  two-pane one (`ExplorerColumns`, in the core).
- With the SFTP side panel open next to an ssh tab, the ● REC badge sits at the top-right corner of the terminal and
  no longer covers the first characters of the first line.

### Security

- Mac and Windows: a line break inside a button {{placeholder}} value (for example, a two-line clipboard) no longer
  splits the command in two, which would have sent the second one without the dangerous-command confirmation.
- Windows: password buttons only type where a password is asked for, as on the Mac, never at a yes/no question, and
  check the line again after reading the saved password.

## [1.2.1] - 2026-12-09

### Fixed

- Windows terminal: the cursor is a block aligned to its cell (with the letter in the background colour; only an
  outline in the inactive pane of a split), double-click selects the word (a whole IP, interface, MAC or path) and
  triple-click the row, and a drag no longer sticks to the mouse when the button release is lost.

### Added

- SFTP/FTP explorer with two panes, like FileZilla, on the Mac and Windows: your computer's folders on the left and the
  server on the right. ← and → copy the selection (whole folders too), and so do dragging rows between the panes and
  double-clicking a file. If something already exists, one question: replace, keep both («name 2») or skip. Deleting
  in the local pane moves to the Trash / Recycle Bin. The local pane can be hidden with «Local pane» and remembers
  the last folder used with each connection.

## [1.2.0] - 2026-11-30

### Added

- Repeated buttons: the button editor (Mac and Windows) marks buttons identical to another in their category and
  offers «Remove repeats»; buttons that only share the name are flagged but kept. Windows refuses to save an
  identical one.
- Session names with spaces (Mac and Windows): the name you see is stored as `# @nombre` and the ssh `Host` stays a
  valid alias. Renaming a saved session keeps its alias, so jumps, favourites, lists and tunnels still find it.
- Macros: short help with a four-step example and per-step-type tips; «Play here» shows the target tab.
- Windows: the SFTP/FTP explorer now looks and works like the Mac one (icon toolbar, breadcrumbs, sortable columns,
  filter, hidden files, connection states, transfers panel with progress and MD5, multi-selection, folder tree, FTP
  password card). Hiding it no longer disconnects.
- Windows: macros editor redesigned like the Mac (macro list, one visible row per step, «In MultiExec»).
- Windows: full theme and highlighting customization (rule list and rule editor with preview, highlight colours,
  per-colour reset and contrast warnings, «Save as new theme», «Export .tema», gallery badges, several themes at
  once, installed-font check).
- Windows: neon glow of the themes and chamfered neon tabs, as on the Mac.

### Fixed

- Uploading a folder could build wrong remote paths when the system gave another form of the same local folder.
- Windows: missing English for several texts; the terminal falls back to Cascadia Mono (not Segoe UI) when the
  chosen font is not installed.

## [1.1.1] - 2026-11-27

### Added

- Windows: button categories can be created, renamed, reordered and deleted from the buttons panel, as on the Mac.
  Changing a button's category moves it to the end of that category.

### Changed

- Windows: the installer, the `.msi` and the portable `.zip` now carry Windows App Runtime 1.5 and Microsoft's OpenSSH
  client inside the app folder, like MobaXterm or SecureCRT. Nothing has to be installed first, the portable version
  runs without administrator rights, and SSH works even when the Windows "OpenSSH Client" optional feature is missing.
  See the [Windows changelog](windows/CHANGELOG.md).

## [1.1.0] - 2026-11-26

### Added

- First official Windows release (Windows 10 2004+ and Windows 11, x64): a one-step `Setup.exe` that installs
  Windows App Runtime 1.5 if it is missing, an `.msi` and a portable `.zip`. See the
  [Windows changelog](windows/CHANGELOG.md).
- Search all logs: regex, match case and whole word, device and period filters, highlighted matches, «N lines in M
  files», copy line or path, and `.log.gz` support. The search engine is shared with Windows.
- Configurable toolbar: Settings → General → «Toolbar» shows or hides each button. New Search (in the output or in all
  logs), Workspaces and SFTP explorer buttons; «+», stop and Settings are always visible.
- The shared session importer reads MobaXterm `.mobaconf` backups that contain sessions and skips stored passwords.

### Fixed

- A new tab gets the keyboard focus when it is opened from «+», ⌘T and the other ways to open one.
- Shared core: files are replaced in one atomic step, credential renames handle CRLF files, and several accents lost
  in the interface text are back.

## [1.0.1] - 2026-11-10

### Fixed
- Neon Glass themes on macOS 26: the toolbar glass could turn grey and the tabs lose their title (hovering brought
  back only the last one). The glass is now the regular one with a veil of the theme's tint, and the status dot of
  unselected glass tabs has no glow.

## [1.0.0] - 2026-11-08

### Added
- Liquid Glass is the default theme for new users (Liquid Glass Light in automatic mode); the setup assistant suggests
  the classic NetDeck neon themes separately. Existing users keep their theme, even if they never picked one.
- macOS 26 Liquid Glass on toolbar buttons, tabs, the «+» menu and chips (never over the terminal; selected and active
  items stay opaque for contrast).
- Accessibility: opaque themes with «Reduce transparency» / «Increase contrast», VoiceOver labels and button traits for
  tabs, sessions and folders, keyboard navigation in themed menus, status dot shapes with «Differentiate without colour».
- 33 new themes (85 in all): ten «Neon Glass» themes that blend macOS 26 glass with neon, with a glow and glass
  tinted in the theme's colour (Neón Tokio, Ámbar, Ácido, Ocaso, Corpo, Hielo, Unidad, Zaibatsu, Nocturna, Sección),
  and five new families: Classic computers (Terminal 3270, Comandante, Ocho bits, Banco de trabajo), Science fiction (Puente
  de mando, Nostromo, Imperio, HAL), Data centre (Rack, Fibra óptica, NORAD, Consola de rescate), Nature, each in light
  and dark (Aurora boreal, Desierto, Volcán, Arrecife: 8 themes) and Retro video games (Portátil verde, Laboratorio, Arcade).
- Screen filters over the terminal (CRT, LCD, phosphor, hologram) with an intensity setting, switched or turned off
  from Settings and from the menu; each theme can bring its own, and they turn off with the Mac's accessibility
  options.
- Your own colours in any theme: a layer of changes with a live preview, a contrast warning, reset, save as a new theme
  and export to a `.tema` file.
- ⌘1…⌘9 to jump to a tab; ⌘Q asks about unsaved Settings.
- Fonts: ⌘+ / ⌘- / ⌘0 per tab (View menu, Settings untouched); the size goes from 8 to 36 pt and shows the real size;
  line spacing (0.9-1.5, also `# @interlineado` per session) and thin strokes; a warning with «Install» when the
  theme's font is missing (Settings and the setup assistant).
- Demo cases for the paste review sheet, Settings → Paste and the Liquid Glass themes.
- CHANGELOG, contributing guide, code of conduct, security policy, issue and PR templates, social preview image.
- README rewritten for 1.0.0 in Spanish and English: what it is and who it's for, a one-minute install, the new themes
  and filters, and an FAQ entry on using it as a SecureCRT or MobaXterm alternative.

### Changed
- The terminal reads only the screen and new rows instead of the whole scrollback (Return with 100,000 lines:
  ~250 ms → under 1 ms; leaving vi/less/tmux no longer rereads the scrollback).
- Swift 6.2 with approachable concurrency: SFTP copies, MD5 and remote edits run off the main thread (`@concurrent`).
- SwiftTerm 1.99.3, swift-png 4.5.2, `actions/upload-artifact` v7.
- The themes' orange is computed to be a real orange with WCAG contrast.
- Favourites are saved with a backup; recents are capped; log search streams grep output with a limit.

### Fixed
- The paste review copies exactly the pasted text (the ⚠ marks live in a ruler).
- The SFTP panel resize cursor no longer sticks; a button password with a newline is rejected.
- Block selection and the mouse no longer drift with CJK fonts (the cell is measured like SwiftTerm does).

## [0.9.13] - 2026-11-08

### Fixed
- «Update now» no longer gets stuck when GitHub answers `504 Gateway Time-out` on the usual `.dmg` link: it only
  accepts an HTTP 200 and falls back to the GitHub API asset download, still checking the published sha256, the app
  id, the version and the signature. Users on 0.9.11 or 0.9.12 install 0.9.13 by hand once.

## [0.9.12] - 2026-11-07

### Added
- **Review before pasting:** pasting more than 3 lines (or anything with dangerous commands) opens a window to review
  the text. Return pastes it whole, in one go; Esc cancels. Turn it off or change the line count in
  Settings → Terminal → Paste. It does not show up while the device is asking for a password.
- **Colours show their real name:** in Settings and in the rule editor, each colour shows the name of the colour you
  actually see in the theme, with its swatch.

### Changed
- **Safer MultiExec and buttons:** a `reload`, `clear ip bgp *` or `write erase` typed with MultiExec asks before it
  goes to several tabs, and buttons with dangerous commands ask for confirmation.
- **Better dangerous-command detection:** commands are checked from their start and without the prompt, including IOS
  abbreviations (`reloa`, `wr er`, `shu`) and Junos, Huawei, Nokia SR-OS and Linux commands. `show`, `no shutdown`,
  `clear counters` and `clear ip bgp * soft` no longer ask.
- **Finer highlighting:** IOS error counters in red only when not 0, BGP `Active`/`Idle` in red, intentional shutdowns
  (`administratively down`, `Idle (Admin)`) in grey, IOS-XR and Huawei syslog, more interface types and fewer false
  positives. The interface rule is up to 5 times faster.

## [0.9.11] - 2026-11-04

### Added
- **One-click unlock:** when the default password is locked, **🔒 “…” · Unlock** shows in the bottom bar.

### Changed
- **A device without your user no longer locks you out:** if the password got in less than 5 minutes ago and another
  device rejects it, it is not locked; you type it that one time. Device lists still lock on the first rejection.
- No offer to save the password of an `ssh` started from inside a session (jump hops).
- Password notices at the top right disappear after 20 seconds without interrupting the login.

## [0.9.10] - 2026-10-31

### Changed
- **Smooth typing:** each key no longer re-reads the whole scrollback; with 2,500 lines the echo drops from 16–30 ms
  to about 3 ms.
- ⌘Q asks when connections are open.

### Fixed
- Return no longer presses “Overwrite” or “Quit”, and Esc no longer accepts a changed host key.
- With Settings open, typing no longer reaches the device underneath (or MultiExec).
- Reopened windows no longer end up under the Dock; a button password keeps its spaces.

## [0.9.9] - 2026-10-30

### Added
- **Group submenus in “+”:** hover a folder to open one of its sessions, or **Open all**.

### Fixed
- **More reliable autopass:** copes with a full scrollback, `clear`, the alternate screen of tmux, screen, less or vi
  and dropped connections; a lone Esc no longer eats the next key.
- Askpass: Return saves, it always says whether the password was saved, and a Keychain error is no longer taken as
  “not there”.

## [0.9.8] - 2026-10-27

### Added
- **Passwords like SecureCRT:** one list of named passwords, picked by name in sessions, groups, buttons and device
  lists, with **New…** next to every selector.
- **Save it?** If you type a password yourself and get in, the app offers to save it in the Keychain.
- **Buttons with the password written in:** typed only at “Password:”, never shown or logged, left out when exporting.

### Changed
- Device lists retry once the devices left at the jump host before any password prompt.

### Removed
- Third-party SSH dependencies: the app only uses macOS's own `ssh`.

## [0.9.7] - 2026-10-27

### Changed
- Password and login buttons and the 🔑 menu also type while the session is connecting.
- Command buttons type nothing at a password prompt and say why.
- Split view: the keyboard stays on the pane you click.
- **The 15-minute block applies only to the default password** auto-typed after ssh/telnet from a session.

## [0.9.6] - 2026-10-27

Includes the work of the unreleased 0.9.4 and 0.9.5.

### Added
- **Multiple windows:** ⌘N opens another; tabs move between windows without dropping the connection.
- Rename a tab; export and import buttons (passwords never travel).
- Editable credential manager and a searchable Keychain catalogue.

### Changed
- Autopass recognises SSH/Telnet commands picked from history or with Tab; a `show run` or banner cannot start a login.
- Keychain access runs in the background.
- Saved sessions use their own password and each jump host's without waiting for other tabs.

### Fixed
- Full screen: the top gap and the tab bar covering the first terminal line.

## [0.9.3] - 2026-10-21

Includes the features of 0.9.2, which was withdrawn.

### Added
- **SFTP beside the SSH terminal**, same host and jumps.
- **Remote editing** of text files up to 5 MB with conflict checks.
- **Workspaces**, **macros**, **SSH tunnels** (`-L`, `-R`, `-D`) and **per-session profiles** (`# @tema`, `# @fuente`,
  `# @prompt`…).
- **Native serial console** with BREAK.

### Fixed
- Tab mouse handling (select, close and drag) that 0.9.2 had broken.
- Keychain passwords with ñ, €, º, accents or `\` were typed wrong.
- Validation of the distributed `.app`, not just the local build.

## [0.9.2] - 2026-10-20 [WITHDRAWN]

Withdrawn: tabs could not be selected or closed with the mouse. Fixed in 0.9.3.

## [0.9.1] - 2026-10-19

### Added
- Rectangular selection (⌥ + drag) and configurable scrollback.
- Backup of sessions before every update, and recovery if the sessions file or its `Include` goes missing.

## [0.9.0] - 2026-10-17

### Added
- Nokia SR-OS highlighting (classic and MD-CLI prompts, ports, alarms) and highlight colours per theme.
- Users with their own rules can add each release's new built-in rules with one click.

## [0.8.12] - 2026-10-16

Nested right-click menus no longer lose the click. Earlier 0.8 releases (0.8.1 – 0.8.11, 2026-10-14 to 2026-10-16)
added the SFTP/FTP browser with atomic copies, MD5 checks, moves on the server and server-to-server copies; adaptive
tabs titled with just the destination; a shared jump-host connection; hardened session import; and the bundled
third-party licences.

## [0.7.0] - 2026-10-14

PuTTY-style mouse, sessions as a tree and one-click updates. 0.7.1 – 0.7.4 fixed the first-run assistant, accented
banners over ssh and drag-to-reorder for tabs and buttons.

## [0.6.0] - 2026-10-14

Paths shown with `~`, private permissions (0700/0600) for the app's data, and documentation.

## [0.5.0] - 2026-10-13

First public release: background update checks (never installs without a click), standard `.dmg` install and
rejection of names, hosts and users starting with `-`.

[Unreleased]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.2.6...HEAD
[1.2.6]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.2.5...v1.2.6
[1.2.5]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.2.4...v1.2.5
[1.2.4]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.2.3...v1.2.4
[1.2.3]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.2.2...v1.2.3
[1.2.2]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.2.1...v1.2.2
[1.2.1]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.1.1...v1.2.0
[1.1.1]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.0.1...v1.1.0
[1.0.1]: https://github.com/Iljonis/Terminal-NetDeck/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.13...v1.0.0
[0.9.13]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.12...v0.9.13
[0.9.12]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.11...v0.9.12
[0.9.11]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.10...v0.9.11
[0.9.10]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.9...v0.9.10
[0.9.9]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.8...v0.9.9
[0.9.8]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.7...v0.9.8
[0.9.7]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.6...v0.9.7
[0.9.6]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.3...v0.9.6
[0.9.3]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.1...v0.9.3
[0.9.2]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.1...v0.9.3
[0.9.1]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.9.0...v0.9.1
[0.9.0]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.8.12...v0.9.0
[0.8.12]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.7.4...v0.8.12
[0.7.0]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.6.0...v0.7.4
[0.6.0]: https://github.com/Iljonis/Terminal-NetDeck/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/Iljonis/Terminal-NetDeck/releases/tag/v0.5.0
