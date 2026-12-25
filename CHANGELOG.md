# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Before 1.0.0 the stored host list, the gRPC API between the app and the core and the data
kept in Shard may change between minor versions.

## [Unreleased]

## [0.5.0] - 2026-12-25

### Added

- **Virtual machines on this device**: an RDP host on 127.0.0.1 can have a QEMU VM behind it
  (disk image, memory, CPUs, UEFI or BIOS). The host list starts, shuts down (ACPI), restarts
  and force-stops it, and shows whether it runs; connecting starts a stopped VM and waits for
  its desktop. QEMU forwards the host's port to the guest's RDP port and can share the host's
  exchange folder into the guest (9p, tag `postern`). The VM's settings stay on this device
  (`vms.json`) and are not synced.
- **A VM's disk passphrase, unlocked by Postern**: kept sealed with Shard's app key, never
  readable in `vms.json`; Postern types it at GRUB's prompt over the VM's serial console.
- **Sound and microphone on remote desktops**: the server's sound plays on this device, and
  a host can let the session record from this device's microphone (off by default). Both are
  switches in the RDP host's form, are synced with the host through Shard, and are read from
  an imported .rdp file (`audiomode`, `audiocapturemode`). Audio goes through PulseAudio
  (PipeWire's too), else ALSA. Existing RDP hosts now play sound; turn it off per host.
- **Switching sessions in full screen**: the bar at the top of a full-screen desktop lists the
  other open sessions. A desktop takes the screen in place of the current one; a terminal brings
  the window back with its tab selected.

### Fixed

- **RDP to GNOME desktops**: sessions to GNOME Remote Desktop failed at once with "The
  connection transport layer failed": it draws only through the graphics pipeline, which
  Postern did not offer. Postern now offers it to every server.
- **Crash during RDP sessions**: Postern quit (SIGSEGV) when FreeRDP logged an error with a
  backtrace, because the unwinder of Flutter's engine took part in it. FreeRDP now logs only
  fatal messages, unless `WLOG_LEVEL` is set.
- Tables: the actions column is as wide as the row with the most buttons, so a row with more
  than four no longer has its last buttons cut off.

## [0.4.1] - 2026-12-22

### Changed

- **Header buttons in fixed groups**: the screens, Settings, and the window buttons, with a
  separator between the groups.

### Fixed

- **Status bar**: the device, the Shard sync status and the version sit at the right edge, as
  in Cellar, instead of in the middle of the bar.

## [0.4.0] - 2026-12-08

### Added

- **macOS app.** `make build-mac` builds `Postern.app` (Apple silicon and Intel) with the core
  inside; `make package-mac` makes a disk image.

### Changed

- **Terminal context menu in the app's style.** Right click in a terminal opens the same menu as
  elsewhere in SelfHold, with the shortcut of each item (Ctrl+Shift+C / V / A) on the right;
  unavailable items are greyed out.
- **Dropdowns match the other SelfHold apps.** A select's list opens under its field and flips
  above it or slides sideways to stay inside the window; segmented controls keep their labels on
  one line on narrow phones.

### Fixed

- **Less CPU while idle.** The green status dot no longer pulses: it made the app redraw the
  whole window on every frame for as long as it was on screen, which cost about half a CPU core
  and made the app sluggish. Only the red error dot still pulses.
- **Window content in a quarter of the window** after closing or opening the laptop lid while
  the app was minimized. The window now gets its right size when it is restored.
- **Android: the app starts.** It stopped at "MissingPluginException (No implementation found
  for method start on channel dev.selfhold.postern/core)": the APK held no core. It now starts the
  core inside the app and syncs through Shard when Shard is installed.
- **RDP full screen: the bar with "Exit full screen" shows at the top edge.** With a fractional
  scale (125 %) it did not appear: it needed the pointer within 2 px of the edge. It now shows
  within 8 px, and when the pointer leaves the window through the top.
- **RDP clipboard: a new copy on the server is no longer replaced by the previous one.** When
  text arrived from the server while this device's clipboard was being read (likelier with large
  text), the older text was sent back to the server and came back here in place of the new one.

## [0.3.0] - 2026-12-02

### Added

- **RDP exchange folder**: each RDP host has a folder on this device
  (`~/.local/share/selfhold/postern/rdp-files/<host id>`), shared into its sessions as the
  drive `\\tsclient\Postern`. In Files, pick the RDP host as a panel to copy to and from
  it; the host list has an **Exchange folder** button for it. Nothing else of this device
  is shared with the server.
- **Images on the RDP clipboard**, both ways: copied on the server, they land on this
  device's clipboard; copied here, they are offered to the server while the desktop has
  focus.
- **Settings** dialog, opened with the gear in the header. The UI language is chosen
  there now.
- **Terminal selection like in a Linux terminal**: Shift+click extends the selection,
  dragging past the top or bottom edge scrolls the view, and holding Shift keeps the mouse
  from a remote program that takes it (htop, mc).

### Changed

- The English/Russian switch left the header; it is in Settings.

### Fixed

- **Linux: the window after a monitor change.** When the monitor configuration changed
  (a monitor plugged in or out, the lid closed, another resolution or scale), the window
  became huge and cut off (X11) or drew into a quarter of itself (Wayland). The window now
  follows the new scale; it may blink once while it does.

## [0.2.0] - 2026-12-02

### Added

- **Full screen for remote desktops**: the desktop alone in the window, entered with
  **Full screen** or Ctrl+Alt+Enter, left with Ctrl+Alt+Enter or the top edge of the
  screen. The tabs and the open section stay as they were.
- **Text on the RDP clipboard**, both ways: copied on the server, it lands on this
  device's clipboard; copied here, it is offered to the server while the desktop has
  focus.

### Fixed

- An RDP connection that needs a user and password the host does not have (or a smart
  card) now says so, naming the server or the gateway, instead of failing without a
  reason.

## [0.1.0] - 2026-12-02

First version (not published as a release).

### Added

- **Postern** (formerly SSH Manager): an SSH terminal, a remote desktop (RDP) client and a
  two-panel file manager in the spirit of Midnight Commander, for Linux. Part of
  [SelfHold](https://github.com/SelfHold); sync through Shard is optional.
- **Hosts**: a list of servers with a name, group, tags, notes and a start folder. Login
  by password, a pasted private key (with an optional passphrase), ssh-agent or an SSH key
  from the Shard safe (fetched for each connection, never stored).
- **Host-key trust**: the server's key is shown with its SHA256 fingerprint on the first
  connection and must be confirmed. A changed key is reported as such and is never
  replaced without an explicit action.
- **Remote desktops (RDP)** through libfreerdp 3: a host can be an RDP host instead of
  SSH. Its desktop opens in a tab next to the terminals, scaled to fit; keys go to the
  server as physical keys, so its keyboard layout decides the characters. Login by user
  (`DOMAIN\user` or `user@domain`) and password, directly or through a **Remote Desktop
  Gateway**. The server's TLS certificate is trusted like a host key (`x509 SHA256:…` on
  the host); FreeRDP's own certificate store is never used.
- **Import .rdp**: reads a file saved by mstsc (address, user, gateway) into a new host;
  what Postern does not do yet (device redirection, sound, RemoteApp, …) is listed and
  left out.
- **Terminal**: tabs of SSH sessions (xterm-256color). Selecting text fills the PRIMARY
  selection, the middle button pastes it, the right button opens a menu (copy, paste,
  select all), Ctrl+Shift+C / Ctrl+Shift+V copy and paste.
- **Files**: two panels, each showing this device or any host, to copy between this
  device and a server or between two servers. Midnight Commander keys: `Tab`, `Enter`,
  `Backspace`, `Ins`/`Space`, `F5` copy, `F6` move, `F7` folder, `F8`/`Delete`, `F2`
  rename, `Ctrl+R` refresh.
- **Sync through Shard** (optional): pairing with a 6-digit code; hosts in Shard's shared
  server list (shared with Cellar, RDP hosts included as `protocol = RDP`), trusted host
  keys and the SSH keys of the Shard safe. With an older Shard the host list is one
  record of this app, merged by host.
- **UI languages**: English (default) and Russian, kept on this device.
- **Linux packages**: deb, rpm and Arch, built with `make package-linux`; they depend on
  GTK 3 and FreeRDP 3.

[Unreleased]: https://github.com/SelfHold/postern/compare/v0.5.0...HEAD
[0.5.0]: https://github.com/SelfHold/postern/compare/v0.4.1...v0.5.0
[0.4.1]: https://github.com/SelfHold/postern/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/SelfHold/postern/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/SelfHold/postern/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/SelfHold/postern/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/SelfHold/postern/releases/tag/v0.1.0
