# Blankweave releases

Blankweave uses stable [Semantic Versioning](https://semver.org/) releases with
two mutually checked pieces of metadata:

- `VERSION` declares exactly one `MAJOR.MINOR.PATCH` version in the release
  commit;
- an annotated `vMAJOR.MINOR.PATCH` Git tag marks that exact commit as released.

Neither is sufficient alone. Blankweave treats an untagged commit as a
development build, and the updater refuses a tag that does not match the
commit's `VERSION`. Annotated tags are required; lightweight tags are not
release boundaries.

For each release:

1. update `VERSION` in the PR;
2. merge the validated PR to `main`;
3. create and push the matching annotated tag on that exact commit;
4. do not advertise or update to the release until the tag is present.

`MIN_ROLLBACK_VERSION` is a separate compatibility floor, not the current
release. The initial floor is `0.1.0`, anchored by the annotated `v0.1.0` tag on
the known-working encrypted-boot and UWSM baseline. Releases older than that are
unsupported.

The initial release sequence is:

- `0.1.0` — known-working baseline;
- `0.1.1` — annotated-tag release infrastructure;
- `0.2.0` — health diagnostics, safe update and bounded recovery, and guided
  repeatable setup.
- `0.2.1` — clarify the first protected-update boundary when no rollback point
  has been recorded yet.
- `0.3.0` — capability-based hardware detection, packages, configuration, and
  widget tooling across Intel, AMD, and NVIDIA systems.
- `0.4.0` — Limine becomes the primary UEFI boot manager, with exact BLS/LUKS
  handoff, native Windows/Linux firmware entries, and retained systemd-boot
  recovery.
- `0.4.1` — prevent ignored trailing UEFI firmware records from aborting Limine
  discovery without a diagnostic.
- `0.4.2` — treat disabled Secure Boot as successful ESP validation instead of
  leaking its boolean probe status into the installer.
- `0.4.3` — always show the Limine menu, extend its timeout for multi-boot
  systems, and expose firmware USB handoff when available.
- `0.5.0` — retire Fuzzel for the native Quickshell launcher, give it a
  clipboard-history view, and round the launcher and lock-screen input.

Config-file schema numbers belong to their individual formats and are not
Blankweave release versions.

## 0.6.0

- Add the optional `voice-dictation` profile for fully local VoxType dictation,
  including a verified `small.en` model, themed status and recovery controls,
  `Super+D` toggle dictation, and F12 push-to-talk.
- Recover transcripts through clipboard fallback and a clickable preview when
  text cannot be inserted, with the latest transcript available in the bar's
  voice panel.

## 0.7.0

- Add display scaling and placement controls to the bar's display panel.
- Make bar placement and visibility configurable: top or bottom, always
  visible, hidden for fullscreen windows, or revealed from the screen edge.
- Preserve user-owned configuration and add persistent overrides for Hyprland,
  Ghostty, Dunst, and Zsh that survive updates and theme changes.
- Fix Intel GPU telemetry and add diagnostics for its monitoring setup.

## 0.8.0

- Add a coding agent allowance widget for Codex and Claude Code, with remaining
  allowance, reset countdowns, stale readings, manual refresh, and low-allowance
  warnings.
- Fully hide the bar in fullscreen without leaving a visible edge, while
  preserving hover-to-reveal.
- Deploy the managed Quickshell and shell-helper trees atomically so live
  reloads never see a missing or partially copied tree.

## 0.9.0

- Add native Settings with live appearance controls and authenticated system
  theme application. Open it with `blankweave settings` or `Super+,`.
- Add per-display brightness, scaling, positioning, confirmed mode changes,
  mirroring, saved monitor setups, night light, and color profiles.
- Share sound output, microphone, local voice dictation, and desktop event
  sound controls between Settings and the bar.
- Add shared Wi-Fi and saved-network controls, Bluetooth pairing, Ethernet
  and DNS settings, airplane mode, and temporary Wi-Fi hotspots.
- Add shared power profile controls, automatic switching for AC/battery and
  low-charge states, plus battery health and supported charge-limit controls.
- Keep XWayland sharp on HiDPI displays, launch Spotify with Wayland flags,
  provide an opt-in MangoHud layout, and keep off-workspace Steam games rendering.
  Steam's interface scale remains its own Accessibility setting.
- Clear the bar's active application name on empty workspaces.
- Keep unfinished Settings controls explicitly labeled as disabled previews.
  The minimum supported configuration rollback release remains `0.1.0`.

## 0.9.1

- Fix launching Blankweave Settings from application launchers when the graphical
  session's PATH does not include `~/.local/bin`.
- Bundle a Settings application icon in the standard hicolor fallback theme so
  it displays even when Qt does not select the GTK icon theme.

## 0.9.2

- Continue desktop setup when an optional profile application fails to download or build, and list failed packages with individual retry commands. Required packages still stop installation on failure; checksum and signature verification remain enabled.
- Explain optional profiles, preview package selections, and allow editing individual sections from the setup review before applying.
- Save private installation logs and show recovery commands that reuse saved choices.
- Check basic installation prerequisites early and show numbered stages, elapsed time, and the active stage on failure.

## 0.10.0

- Add persistent idle timeouts to Settings with separate dimming, locking,
  screen-off, and sleep delays for battery and plugged-in use.
- Add mouse and touchpad controls, keyboard layouts and switching shortcuts,
  and an editor for the bundled desktop keyboard shortcuts with conflict checks.
- Add persistent text and pointer sizes, reduced motion, and high contrast,
  shared with compatible applications through desktop settings.
- Choose default applications for links, folders, documents, and media.
- Manage notifications with do-not-disturb, quiet-hours schedules, and per-app
  popup muting shared between Settings and the bar.
- Manage startup applications for the next sign-in and sites that open as web
  applications.
- Choose per-display wallpapers and fit modes that survive connector changes.
- Customize bar widget visibility and order within each section.
- Show system information and run read-only diagnostics from Settings.
  The minimum supported configuration rollback release remains `0.1.0`.

## 0.11.0

- Complete the remaining native Settings sections for VPNs and file sharing,
  hibernation, assistive tools, installed applications and permissions, storage
  and backups, updates, firmware, accounts, date and time, and printing/scanning.
- Explain missing packages, unsupported hardware, unavailable services, and
  setup requirements with actionable guidance.
- Search individual settings and navigate directly to the matching control.
- Preserve non-secret operation drafts across navigation and failed operations,
  with explicit retry and review when available targets change.
- Expose primary actions directly and place secondary tasks in themed menus.
- Track background operations across categories with status, elapsed time,
  expandable reports, explicit copying, and session-only dismissal.
- Use consistent themed controls, switches for on/off preferences, and a
  validated number control for backup retention. Fix Settings launcher startup
  and unnecessary sidebar scrollbars.
- Keep protected operations behind authorization and confirmation, with stale
  target checks and capability-aware behavior. Hardware-specific operations
  remain dependent on installed tools and supported devices.
  The minimum supported configuration rollback release remains `0.1.0`.

## 0.12.0

- Add inherited, validated theme design tokens for spacing, shapes, typography,
  sizes, motion, and gradient materials. Existing themes retain their defaults;
  user text scaling, high contrast, and reduced motion take precedence.
- Add the opt-in Aurora theme with dark and light palettes, subtle gradients,
  restrained corners, and matching wallpapers. Preserve the selected theme on
  update.
- Give Settings quieter category selection and shared geometry. Keep controls
  usable with larger fonts, custom padding, and borderless themes while retaining
  visible keyboard focus.
- Match the managed Hyprtoolkit screen-sharing picker to desktop colors, fonts,
  sizing, and corner treatment while preserving personal configurations.
- Keep launcher display placement and search state stable through focus changes
  and display disconnection. Cancel delayed push-to-talk starts when the key is
  released before recording begins.
- Add an independent persistent system-bell control, compositor version and
  deprecation diagnostics, and syntax checks for saved monitor layouts.
- Validate generated configurations with the real Hyprland parser in CI.
  The minimum supported configuration rollback release remains `0.1.0`.

## 0.13.0

- Install and update the newest valid tagged release even when main has newer
  unreleased commits. Preserve the selected theme when reapplying configuration.
- Resume cancelled setup, validate boot layouts before changes, account for
  disk encryption when choosing sign-in, and improve update/rollback safeguards.
- Add first-login guidance, startup recovery prompts, an uninstall footprint
  preview, command help, and Bash/Zsh completions.
- Add fullscreen, window movement and resizing shortcuts, improve lid handling
  and lock-screen recovery, and save screenshots before copying them.
- Make bar panels keyboard navigable, unify volume and brightness feedback,
  show low-battery warnings over fullscreen, and bound background polling.
- Rank recently used applications, launch terminal applications in Ghostty,
  exclude clipboard entries marked secret, and support clipboard-history deletion.
- Improve Settings search, direct navigation, confirmations and action feedback;
  show preference-file locations and expand keyboard, touchpad, date, drives,
  updates, package-cache cleanup, and printer controls.
- Improve theme contrast, accessibility sizing, locale-aware clocks and weather,
  and validate complete theme renders before replacing generated files.
- Fix default application handlers, Thunar integration, managed font defaults,
  and terminal startup and editing keys. Expand regression coverage and document
  hardware and fresh-install checks in `docs/ux-audit.md`.
  The minimum supported configuration rollback release remains `0.1.0`.

## 0.14.0

- Redesign the bar as three floating glass islands that the compositor blurs.
  Widget states are pills inside the islands, the current workspace is a pill
  that slides between workspaces, and panels and tooltips float a fixed gap
  from the bar at either screen edge.
- Give control panels, the launcher, notifications, and the volume,
  brightness, low-battery, welcome, and dictation toasts the same blurred
  glass, with rounder corners and controls and sentence-case panel text.
  Obsidian and Moss panels are more translucent; a theme's palette still
  decides how much shows through.
- Show CPU, GPU, and memory as ring gauges. Exact figures remain in their
  tooltips and panels.
- Restyle the lock screen with a frosted wallpaper, a panel sized to its
  content, and a pill password field.
- Keep workspace buttons reachable from the screen edge, and stop hover
  highlights from flashing grey.
- High contrast keeps solid surfaces, and reduced motion makes the new
  transitions immediate. Themes can tune the bar inset, island padding, popup
  gap, and bar, panel, control, notification, and lock-field corners through
  design tokens.
  The minimum supported configuration rollback release remains `0.1.0`.

## 0.14.1

- Offer 133% and 167% display scaling wherever they divide the display's
  resolution into whole pixels, in both Settings and the bar's display panel.
  A 4K display at 133% gives a 2880 × 1620 desktop, between 125% and 150%.
  The minimum supported configuration rollback release remains `0.1.0`.

## 0.15.0

- Draw notifications in the shell instead of Dunst. Up to four cards show at
  the top right of the focused monitor, newest first: click to run the
  notification's action, right-click to dismiss, and use the buttons for its
  other actions. Low-urgency cards stay four seconds, normal six, and critical
  ones until dismissed; a hovered card waits, and cards wait while you are
  away from the keyboard.
- Keep the last 100 notifications in the bar's notifications panel, where they
  can be shown again, removed, or cleared.
- Do Not Disturb, quiet hours, and per-application muting work as before from
  Settings, the bar, and the launcher. Critical alerts still appear while Do
  Not Disturb is on.
- Dismiss the newest notification with `Super+BackSpace`; the key can be
  changed in Settings.
- Dunst is no longer installed or started, and its package is left in place on
  existing systems. The update removes Blankweave's own Dunst configuration
  and stops Dunst from taking over notifications again. A personal Dunst
  configuration is left untouched, and `overrides/dunst.conf` is kept on disk
  but no longer read.
- Keep an open bar panel open when the volume or brightness indicator, a
  notification, the low-battery warning, or the dictation transcript
  disappears.
  The minimum supported configuration rollback release remains `0.1.0`.

## 0.16.0

- Add Frame, an optional bar style chosen in Settings. The bar becomes a thin
  margin with the workspace, the clock, and one place that shows whatever needs
  attention; the controls appear under the pointer. Islands stay the default.
- Give workspaces names. A name is suggested from the open project or
  application, and one you type always wins. Numbers and their keys are
  unchanged.
- Add a workspace overview with pictures of the windows, opened with
  `Super+Ctrl+W` or, in Frame, by resting the pointer on the workspace name.
- Show a legend of the `Super` shortcuts while `Super` is held by itself. It can
  be turned off in Settings.
- Find open windows and named workspaces in the launcher.
- Show work in progress from scripts and agents with `blankweave activity`;
  `blankweave activity run -- <command>` follows a command to its end.
- Keep the bar steady while the pointer rests on it in the hiding modes.
  The minimum supported configuration rollback release remains `0.1.0`.

## 0.16.1

- Keep the workspaces in number order in Frame. Switching moves only the
  highlight; the current workspace used to jump to the front of the row.
- Fill the current workspace's whole block with the accent colour, name
  included, and always show empty workspaces, in quieter text.
- Put the small map of the current windows before the numbers, in a fixed
  place. An empty workspace shows an empty outline. Clicking the map or the
  current workspace opens the overview.
  The minimum supported configuration rollback release remains `0.1.0`.

Install and update select the highest stable SemVer annotated `vX.Y.Z` tag
reachable from `origin/main` whose commit's `VERSION` matches. Unreleased main
commits, lightweight tags, mismatched tags, and off-main tags are ignored.
The managed `main` branch stops exactly at that release. `update --check`
notes when main has unreleased commits. `update --to vX.Y.Z` selects a specific
newer release under the same ancestry and rollback-floor rules; it supports
`--check`, `--dry-run`, and `--yes`, but cannot combine with `--reapply`.
Downgrades use `blankweave rollback`.
