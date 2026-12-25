# Postern — Design Specification

How Postern applies the SelfHold desktop design manifest (`DESIGN_MANIFEST_DESKTOP.md` in the
SelfHold workspace). The manifest holds the rules shared by every app; this file holds the
decisions that are Postern's own. If a fact would change when copied into another app, it
belongs here, not in the manifest.

## Shell

Postern is a **page app** (manifest § 4.1): header with nav links, canvas, footer.

- Header groups (manifest § 5.1): no actions; screens (Hosts, Terminal, Files, Shard) | settings
  (one icon button: there is no sign-in, so no identity anchors) | window buttons. The phone
  header: the connection dot and the settings button, then (desktops) a separator and the
  window buttons.
- The window has no tray: closing hides the window at once, stops the core (closing every SSH and
  RDP session) and quits.
- The Files section is a two-panel file manager: two equal panels, each showing this device or a
  host; F5 copies and F6 moves the selection into the other panel.

## Tabs: session tabs

Postern uses the manifest's **session tabs** (§ 7.1). Decided: this is the right kind for Postern,
and it differs from Cellar's document tabs on purpose.

**Why.** A Postern tab is a live connection (an SSH terminal or a remote desktop), not a document.
The first thing a user needs to see on it is whether the session is still alive, which is why
every tab carries an `HmDot`. Users keep a few of them open, not dozens, so each tab can be a
separate bordered chip with room for its own actions (full screen for a remote desktop, close).
The chips also read as "connections" next to each other, the way the header's nav links do.

Spec (`presentation/terminal/terminal_screen.dart`, `_Tabs`, `_Tab`):

| Property | Value |
|---|---|
| Strip | 32 px, scrolls horizontally, tabs `Hm.gapXxs` (8 px) apart |
| Tab | radius 8, padding 12 left / 4 right, 1 px `border` |
| Active | `accent` at 0.08, border `accent` at 0.30, title and icon `accent` |
| Idle | transparent, title `muted`; hover adds 0.10 of `accent` |
| Content | `HmDot` (open: `ok`, otherwise `error`), 8 px, a 14 px desktop icon for RDP sessions, the title in `HmText.nav` |
| Actions | `HmIconButton`s: full screen for RDP ("Full screen (Ctrl+Alt+Enter)"), close |
| Content | the sessions stay connected while their tab is not shown |

Don't:

- Use square document tabs here, or drop the dot.
- Close a session because its tab lost focus.

The full-screen bar (`presentation/terminal/fullscreen.dart`) carries the other open sessions
after a 1 px divider: the tab chip's dot, icon (desktop or terminal) and title, without its
actions, `muted` and `accent` on hover. A desktop chip moves full screen to that desktop; a
terminal chip leaves full screen and selects its tab. The list scrolls past half the screen width.

## Terminal

- The terminal takes every key; app shortcuts inside it use Ctrl+Shift (copy, paste, select
  all: Ctrl+Shift+C / V / A) or Ctrl+Alt (Ctrl+Alt+Enter).
- Right click opens the terminal context menu (`showContextMenu`) with the shortcut of each item
  on the right; Copy is disabled without a selection, Paste in a read-only terminal.
