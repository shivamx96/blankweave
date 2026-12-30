# blankweave

Arch Linux + Hyprland bootstrap with capability-based hardware detection. Deploys a complete desktop environment (Quickshell, Ghostty, PipeWire, etc.) across Intel, AMD, and NVIDIA systems without machine-class branches.

## Architecture

```
blankweave/
  defaults/          # Universal configs, deployed to ~/.local/share/blankweave/
    hypr/            # Hyprland configs (keybindings, animations, window rules, etc.)
    quickshell/      # Native status bar, launcher, and notifications; shared UI primitives, services, modules
    ghostty/         # Terminal emulator
    shell/           # Helper scripts (wallpaper, theme toggle, OSD popups, monitoring)
    themes/          # Bundled themes: palette, lock treatment, wallpapers, splash art
    webapps/         # Manifest of bundled web apps (name, URL, icon URL)
    plymouth/        # Boot splash: script template, master artwork to tint
    fontconfig/      # Font fallback config
    xdg-desktop-portal/  # Portal routing (hyprland → gtk fallback)
    applications/    # Desktop entries (Settings)
    spotify-launcher/  # Wayland launch flags (desktop profile)
    mangohud/        # Default overlay layout (gaming profile)
  packages/
    base.txt         # Required pacman packages (shared)
    aur.txt          # Required exact AUR packages (shared)
    profiles/        # Optional user-selected package profiles
    capabilities/    # Packages selected by detected hardware capabilities
    install.conf.example  # Versioned, non-executable selection example
    setup.conf.example    # Versioned, non-secret first-run choices example
  bin/blankweave       # User-facing version/update command
  bootstrap.sh       # First-install managed-checkout bootstrap
  migrations/        # Ordered, user-scoped, run-once migrations
  scripts/           # Installer/update support, wallpaper and splash renderers,
                     # theme-system.sh (root-side theme sync)
  install.sh         # Internal apply engine (also usable by developers)
  VERSION            # Intended stable SemVer for the release commit
  MIN_ROLLBACK_VERSION # Oldest supported configuration rollback release
  RELEASES.md        # Release, annotated-tag, and rollback-floor policy
```

### The rename from hyprarch

The rice was hyprarch until 2026-08-29. Everything user-facing now says
blankweave — the command, `~/.local/share/blankweave`,
`~/.config/blankweave`, the state and cache directories, and the Plymouth
theme — and the transition is handled in two places: `bin/hyprarch` is a
shim that execs `bin/blankweave`, because
an installed `hyprarch update` fast-forwards and then execs that path from
the new revision; and `scripts/relocate-legacy.sh` (user-scoped, idempotent, run
by `install.sh` before anything is read) renames the old directories
wholesale so the theme selection, preferences, and user wallpapers carry
over, and `install.sh` then repoints `REPO_DIR` because the managed checkout
moved with them. `bin/blankweave` and `bootstrap.sh` accept only
`shivamx96/blankweave`.
Old migrations keep their old paths — they are history, and a fresh install
finds nothing at them.

### Install and update lifecycle

1. `bootstrap.sh` clones the trusted `main` branch with full history to
   `~/.local/share/blankweave/repository`, selects the newest release (the
   highest-SemVer annotated `vMAJOR.MINOR.PATCH` tag reachable from
   `origin/main` whose commit's `VERSION` matches), leaves the checkout
   exactly at that release, and hands off to `blankweave setup`. With no
   valid release it stops with a clear message.
2. Guided setup reviews profiles, theme, optional Git identity, and local SSH
   key generation before saving strict data configs and invoking `install.sh`,
   which deploys the public command to
   `~/.local/bin/blankweave` along with the desktop configuration.
3. `install.sh` runs `scripts/run-migrations.sh` as the normal user only after a
   successful apply. Applied migration filenames are recorded under
   `${XDG_STATE_HOME:-~/.local/state}/blankweave/`.
   Managed Quickshell and shell-helper trees are staged beside their destination
   and atomically exchanged by `scripts/deploy-tree.sh`; never delete the live
   Quickshell tree before replacement because its watcher reloads immediately.
4. `blankweave update` selects the newest release by the same rule
   (`scripts/release-version.sh`), so unreleased commits on `main` never
   block an install or an update; `--check` mentions them in one neutral
   line. It then validates the origin, branch, clean worktree, target
   ancestry, matching annotated release tag, installer config, and package
   manifests, and fast-forwards only to the selected release commit. The
   target version must advance and its rollback floor must include the
   current release. `--check` only fetches and reports; `--dry-run` also
   validates and prints the target install plan. `--to vMAJOR.MINOR.PATCH`
   picks a specific newer release under the same checks and cannot be
   combined with `--reapply`; going back is what rollback is for.
5. A real update writes the previous/target revisions and private diagnostic
   logs under `~/.local/state/blankweave/recovery/`. Recovery metadata pairs
   each revision with its SemVer release and enforces `MIN_ROLLBACK_VERSION`.
   An existing root Snapper
   configuration receives paired pre/post snapshots. The postflight doctor
   must pass before the recovery state is marked complete.

First installation is defensive. `bootstrap.sh` hands an existing checkout
with no recorded installed revision to `setup` rather than `update`, and a
cancelled setup prints the command that resumes it. Preflight runs before
any system change: it removes a stale temporary sudoers file, checks root
block-device ancestry for encryption, and calls the read-only `--check`
modes of the boot configuration helpers so an unsupported boot layout stops
there. On an unencrypted or unrecognised root, setup defaults to
password-required sign-in and skips the passwordless keyring unless the user
explicitly chooses automatic sign-in; the review always states that the disk
passphrase is the login. An existing installation keeps its sign-in policy.
The temporary installer sudo rule is limited to `/usr/bin/pacman`. Doctor
warns when automatic sign-in is active without confirmed root encryption
and fails on a leftover installer sudo rule, without naming devices.

A first install ends on one plain block and nothing technical after it:
the restart command, what sign-in will ask for under the chosen policy,
five keys, and `blankweave doctor`. Only a first install writes the
user-state `welcome-eligible` marker; with it and the `welcomeShown`
preference unset, the shell shows a one-time welcome card on the focused
monitor (`Modules/WelcomeCard.qml`), which never takes focus from an active
application, yields to the low-battery warning, and is completed by
dismissal or by opening the launcher or Settings. An update never shows it.
`blankweave welcome` and the About page show it again.

`blankweave doctor` delegates to `scripts/doctor.sh` and is strictly read-only:
checks may report warnings or failures but must not repair files, restart
services, or contact the network. Interactive use offers a full scan by default
and may prompt for sudo only to run the root-owned boot helper installed at
`/usr/lib/blankweave/doctor-boot`; the rest of the checks remain in the invoking
user's context. `--full` explicitly requests that path, `--normal` forbids
elevation, and non-interactive use defaults to normal. Update preflight and
postflight checks must pass `--normal`. A failure exits non-zero; warnings alone
do not. `--report` may include versions and session types, but must not expose
usernames, home paths, hostnames, network addresses, disk identifiers, UUIDs,
or hardware serial numbers.

Doctor checks the system against the saved sign-in policy rather than
assuming automatic sign-in: automatic expects the tty1 autologin drop-in and
the passwordless default keyring, password sign-in expects no drop-in and no
passwordless keyring, and a missing policy keeps the automatic expectations.
Every warning and failure ends with a short `remedy:`. A validator's own
message is shown, bounded and indented, in normal output and omitted from
`--report`, because it cannot be made reliably private.

`blankweave uninstall` previews the footprint and changes nothing;
`--apply` needs a terminal confirmation or `--yes`. The installer records
before-and-after ownership of what it writes under
`/var/lib/blankweave/uninstall/` (`scripts/uninstall-footprint.py`, shared
with the uninstaller so the two cannot drift). Removal needs proof of
ownership, meaning matching deployed content or an exact symlink target;
recorded originals are restored, and modified or unproven files stay and
are reported. Packages are never removed, personal configuration needs
`--purge-config`, and boot cleanup removes only tokens the installer added.
Test it only against sandbox roots. Every command answers `help <command>`,
`--help`, and `-h` without naming internal scripts, an unknown command
suggests the closest one, and bare `blankweave theme` prints status rather
than applying. Zsh and bash completions install under
`~/.local/share/zsh/site-functions` and
`~/.local/share/bash-completion/completions`; `tests/readme.sh` fails when
the README or the completion disagrees with the commands, flags, keys, or
paths that exist. The GCR SSH agent socket is a seeded-once default, and
the managed profile exports it only when `SSH_AUTH_SOCK` is unset. Doctor
lists non-loopback listening ports when no firewall is active and never
changes firewall state. The Archinstall baseline carries no personal
regional defaults.

`blankweave rollback` is deliberately a Blankweave configuration rollback. It
resets only the already-validated, clean managed checkout to the recorded
previous commit and runs that revision's installer to converge managed files.
It does not downgrade packages, delete user data, or automatically restore a
Snapper snapshot. Applied migrations remain forward-only and are not removed
from their ledger. Keep this boundary explicit in help and failure messages.

Rollback performs no system upgrade and no database refresh: `bin/blankweave`
passes `BLANKWEAVE_PACKAGE_POLICY=missing-only` to the installer, which then
installs only manifest packages that are absent, from the local databases and
cache, and stops before deploying anything if that would change an installed
package or cannot be resolved offline. An update keeps the full `-Syu`
(partial upgrades are unsupported on Arch). A recovery release whose installer
predates the policy cannot honour it, so rollback to one says that it will
also upgrade the system and proceeds only after a yes on a terminal or with
`--allow-upgrade`; never make that path refuse outright, because rollback is
the recovery tool.

A real update prints the release transition and the upgrades already known
to the local pacman databases, with kernel, GPU driver, Hyprland, and
Quickshell called out, then asks for confirmation when stdin is a terminal;
`--yes` skips the question and a script without a terminal applies as before.
`blankweave update --reapply` converges the current release again without
advancing it, with the same summary, confirmation, and system upgrade; it is
the repair command that doctor remedies and the "already up to date" message
name. Its recovery records live under `recovery/reapply/` so a repair never
replaces the previous-release rollback point. Every apply runs under
`systemd-inhibit --what=shutdown:sleep:idle` when available. When the running
kernel's module directory is gone afterwards, the CLI says a restart is
required and writes `$XDG_RUNTIME_DIR/blankweave/restart-required`; the power
panel shows "Restart to finish updating" while that marker exists, and
Settings › Updates offers a confirmed Restart; no bar indicator does.

`VERSION` is a stable `MAJOR.MINOR.PATCH` declaration, not a config schema. A
commit becomes a release only when the matching annotated
`vMAJOR.MINOR.PATCH` tag points to that exact commit; lightweight tags and
untagged commits are not releases. Follow `RELEASES.md` for every release and
treat `MIN_ROLLBACK_VERSION` as an explicit compatibility decision.

Do not add a public `blankweave install` command. First installation is the
bootstrap plus `blankweave setup`; subsequent convergence is `blankweave
update`. `setup --non-interactive` requires both saved configs and is the
repeatable-provisioning path.

`install.sh` distinguishes requirements from first-run defaults.
NetworkManager, Bluetooth when detected, the package-cache timer, and the GPU
access groups are asserted on every apply. Tailscale, Docker, docker group
membership, and the zsh login shell are seeded once, each recorded as a
marker under `~/.local/state/blankweave/defaults-seeded/`; an installation
that predates the markers is treated as already seeded, so an update never
re-enables something the user turned off, while a profile selected later
still seeds its service once. Ownership repair covers only the trees and
files the installer deployed, without following symlinks; never recursively
`chown` `~/.config`, `~/.cache`, `~/.local`, or the managed checkout.

### Login and graphical session

Blankweave assumes its root filesystem is LUKS-encrypted. It configures
`getty@tty1` to log in the installed user automatically, and the managed shell
profile starts Hyprland with
`uwsm start -e -D Hyprland hyprland.desktop` only when
`uwsm check may-start` approves the local tty1 login. SDDM is neither installed
nor enabled. During an upgrade, it is disabled and uninstalled without stopping
the current SDDM-launched session; the console login takes over after reboot.
The getty uses `--skip-login --nonewline --noissue` so Arch's issue banner does
not appear between Plymouth and Hyprland; tty2 and the other consoles remain
normal recovery logins. The boot command line hides the VT cursor globally, so
`/etc/issue.d/blankweave-cursor.issue` restores it on those recovery gettys;
tty1 suppresses issue files and remains clean during the graphical handoff.
The profile sends the small UWSM controller's stdout/stderr to
`~/.local/state/blankweave/uwsm-session.log`; compositor and application units
still log normally through the user journal.

The profile is POSIX-compatible (it is sourced by `.zprofile`) and supervises
UWSM instead of `exec`ing it. It rotates the controller log to
`uwsm-session.log.1`, and after the session ends it leaves the login shell
silently so getty restarts the desktop under automatic sign-in or returns to
the password prompt, exactly as the former `exec` did. Only a failed start is
held: a non-zero exit within the first minute, or a zero exit in under ten
seconds unless `wayland-wm@hyprland.desktop.service` reports
`Result=success` with an activation from this attempt. A session that ran for
a minute or more always restarts, whatever its status, so a late compositor
crash or a controller that reports its stop signal never strands the user at
a prompt. On a failed start the profile restores the VT cursor, clears the
screen, prints the last controller-log lines with the recovery commands
(`journalctl --user -b -p warning`, `blankweave doctor`, `blankweave
rollback`, `start_desktop`, Ctrl+Alt+F2), and leaves a working shell. A
boot-scoped marker under `$XDG_RUNTIME_DIR` stops later tty1 logins from
looping back into the failure; they print a one-line reminder instead, and
`start_desktop` clears the marker and logs in again. The healthy path prints
nothing, because any character on tty1 would flash during the Plymouth
handoff. `tests/session-profile.sh` drives all of this with a stubbed UWSM
under sh, bash, and zsh; never exercise the developer's live login path.

The session start does not depend on the login shell.
`scripts/configure-session-profile.sh` installs the root-owned
`/etc/profile.d/blankweave-session.sh`, which sources the current account's
managed profile when it exists, so sh, bash, and zsh logins all reach it and
other accounts see nothing; fish does not read `profile.d`. Because
`/etc/profile` runs before the user's own startup files, the hook steps
aside for a zsh login whose `.zprofile` still sources the managed profile:
that session keeps starting from `.zprofile`, after the user's exports. A
shell-local guard makes a second source of the profile a no-op.

Do not restore a graphical-startup Hyprlock. The LUKS prompt is the boot-time
authentication boundary. Hyprlock remains in manual keybindings and in
Hypridle for idle, suspend, and resume protection.

Every managed Hyprlock launch goes through `shell/lock.sh`, which returns
immediately and serializes startup so repeated requests never create a second
client. Manual locking (the key and the power panel) calls it directly and
must work without Hypridle; the managed Hypridle configs use it as `lock_cmd`
behind their `loginctl lock-session` idle and before-sleep paths. The lock
shortcut and the hardware media controls carry `locked = true` (`lock`,
`volume-up`, `volume-down`, `volume-mute`, `mic-mute`, `media-play`,
`media-pause`, `media-next`, `media-previous`, `media-stop`, `brightness-up`,
`brightness-down`) and nothing else does: the launcher and session exit stay
unavailable while locked. With `misc.allow_session_lock_restore`, pressing
the lock shortcut on Hyprland's "lock screen died" page starts a fresh
Hyprlock instead of forcing a trip to tty2. Keep that exact set consistent
between the Lua, the shortcut catalog, Settings verification, and the parser
test.
`misc.key_press_enables_dpms` and
`misc.mouse_move_enables_dpms` wake a display that idle turned off.

### Config deployment flow

1. `hardware-capabilities.sh` detects GPU vendors, battery/display controls,
   Bluetooth, audio firmware, and gaming support
2. Copies `defaults/` → `~/.local/share/blankweave/` and records
   `hardware-capabilities.json`
3. Selects GPU environment, monitor, and Hypridle configuration from those capabilities
4. Launches Quickshell directly from `~/.local/share/blankweave/quickshell/`
5. Symlinks app configs: `~/.config/ghostty/` → `~/.local/share/blankweave/`,
   plus the profile-gated `spotify-launcher.conf` and `MangoHud/MangoHud.conf`
6. Runs `theme-apply.sh` as the user, rendering
   `ghostty/config`, `hyprlock-theme.conf`, and `~/.config/blankweave/theme.lua`
   from their `.tmpl` sources and writing `~/.config/blankweave/theme.json`

### Hyprland config hierarchy

```
~/.config/hypr/hyprland.lua         # Managed symlink to hypr/entry.lua; requires:
  ├─ ~/.local/share/blankweave/hypr/hyprland.lua   # Main config, requires:
  │    ├─ env.lua                   # Global env vars (Wayland, cursor size)
  │    ├─ keybindings.lua           # All keybinds
  │    ├─ windowrules.lua
  │    ├─ input.lua
  │    ├─ animations.lua
  │    ├─ autostart.lua             # hyprland.start event commands
  │    └─ ~/.config/blankweave/theme.lua  # Window borders from the active theme,
  │                                   # rendered by theme-apply.sh; pcall + fallback
  ├─ ~/.config/hypr/env.lua         # Capability-selected GPU driver env vars
  ├─ ~/.config/hypr/monitors.lua    # Capability-selected display config
  ├─ ~/.config/blankweave/monitors.lua  # User monitor arrangement, generated by
                                      # monitor-layout.sh; loaded via pcall, absent until used
  ├─ managed voxtype.lua              # Only when the voice profile is enabled
  └─ managed user-overrides.lua       # Loads ~/.config/blankweave/overrides/hyprland.lua last

~/.config/hypr/{hyprlock,hypridle}.conf remain Hyprlang configs for the
companion tools; only the Hyprland compositor config uses Lua.
```

## Key patterns

### Universal vs capability-selected state

- **defaults/** contains universal configs plus the small hardware config variants.
- **packages/capabilities/** contains additive manifests for detected hardware.
- Machine labels and host directories are forbidden; add or consume a capability instead.

### Symlink strategy

Ghostty and Fontconfig are symlinked from `~/.config/` back to `~/.local/share/blankweave/`. Quickshell runs directly from the deployed defaults. This means:
- Running `blankweave update` updates the managed checkout and reapplies configs
- Users can break a symlink and replace it with a custom file to override

`scripts/user-config.sh` owns deployment of user-facing config entry points.
Use `user_config_link` instead of deleting existing files or foreign symlinks.
Only Blankweave's exact symlink or a byte-identical known legacy generated file
may be adopted. Unknown regular files, directories, and foreign symlinks
(including dangling links) stay untouched. Hyprland's generated root entry and
capability-selected configs now live under the managed `hypr/` directory;
the matching paths under `~/.config/hypr/` link to them on fresh installs.

A config the application rewrites itself is seeded as a regular copy with
`user_config_seed`, never linked: Thunar's custom actions
(`~/.config/Thunar/uca.xml`, so "Open Terminal Here" runs Ghostty) are copied
only when missing or byte-identical to the packaged default passed as a
comparison file. Thunar stamps its own copy on first run, so the
`thunar-terminal-action` migration repoints only the exact stock exo command
for profiles that already opened it. Trash, removable drives, and thumbnails
come from `gvfs`, `udisks2`, and `tumbler` in the required manifest; without
`gvfs`, Thunar's Delete is permanent.

Fontconfig is linked as `~/.config/fontconfig/conf.d/50-blankweave.conf`:
fontconfig loads only `conf.d` names that start with a digit, so the former
`local.conf` was never read. The file maps the toolkit aliases (`system-ui`,
`ui-sans-serif`, `ui-monospace`) onto the generics and prefers the rice's
typefaces with `binding="strong"`; a weak alias loses to the system defaults
for sans-serif. Check any change with `tests/fontconfig.sh`, which runs
`fc-match` in a sandboxed config tree. GTK applications ignore the generic
alias for their interface font, so `theme-apply.sh` also writes the resolved
`design.typography` families to GSettings `font-name` and
`monospace-font-name` and merges `gtk-font-name` through `gtk_settings.py`.
Only the family follows the theme; the size stays at GTK's 11 pt and text
scale remains with `interface-settings.py`.

Core keys never name an optional application. `shell/open-default.sh
<role>` delegates to `default-apps.py`, which shares the Settings resolver:
`Super+B` opens the effective handler for `https`, `Super+E` the handler
for folders, and the terminal stays Ghostty. The bar's URL and folder
actions go through the same helper, and every direct bar or key command
checks that its tool exists; a missing one produces a single transient
notification naming it, whose default action opens the relevant Settings
row. A base install with no browser is supported. `tests/action-manifests.sh`
audits every command a default binding or bar action runs against the
required manifests or that degradation path. `default-apps.py seed` also
gives web links and folders a default where the user has none: Zen, then
Firefox, then Helium, then any other registered browser, and Thunar for
folders.

The managed zshrc never downloads code. The prompt and plugins come from
packages (powerlevel10k, fzf-tab, and the Oh My Zsh git snippets from the
AUR manifest; autosuggestions, syntax highlighting, completions, and
history search from the repositories) and are sourced from their packaged
paths only when readable, so a missing one degrades to a plain prompt.
Completion initialises first, fzf-tab before autosuggestions, syntax
highlighting last, then `zsh-keys.zsh`, then personal overrides and the
preserved custom tail. The powerlevel10k wizard is disabled: a user's
`~/.p10k.zsh` wins over the managed lean default in `shell/p10k.zsh`, and
`p10k configure` still works. `tests/zsh-startup.sh` starts an interactive
shell with failing `git`/`curl`/`wget` stubs to prove startup stays offline.
The managed profile defaults `EDITOR` to nano (required), `VISUAL` to
`EDITOR`, and `BROWSER` to the effective-browser helper, never replacing a
value already set. `wireless-regdb` is required with the Wi-Fi capability.

Ghostty sends the standard Home and End sequences; never remap keys in the
terminal to work around the shell, because the remap reaches every program
(Home incremented numbers in vim). Line-editor bindings for Home, End,
Delete, Ctrl+arrows, and Ctrl+Backspace/Delete live in `shell/zsh-keys.zsh`,
sourced by the managed `.zshrc` after plugins and before personal overrides,
and tested without plugins by `tests/zsh-keys.sh`.

`default-apps.py seed` runs as the user on every apply and gives video and
audio to mpv, images to Loupe, and PDF to Papers only where the user has no
explicit default; it uses the Settings helper's lock and atomic writer and
skips symlinked or malformed preference files.

Seed `~/.config/blankweave/overrides/` from `defaults/overrides/` only for missing
files. Its Lua settings load after all compositor defaults, including voice
bindings. Missing Lua overrides are optional, but syntax/runtime/read errors in
an existing file must reach the compositor validator. Ghostty includes its
override with native `config-file`. Zsh sources
`overrides/zsh.zsh` before its legacy marked custom tail, preserved verbatim.
Fully custom config entry points retain responsibility for loading overrides.

### HiDPI and XWayland

`hyprland.lua` sets `xwayland.force_zero_scaling`, the Hyprland wiki's HiDPI
treatment: XWayland cannot scale itself, so a scaled compositor would otherwise
stretch its 1x output into a blurry window and hand the client a shrunken
screen (a 4K panel at 1.5 looks like 2560x1440 to a Proton game, which then
cannot offer its native resolution). Unscaled XWayland windows are sharp and
see the physical panel, at the cost that a client which cannot read the
compositor scale draws small. The session's own toolkits are already steered
to Wayland by `env.lua`, so the holdouts are Steam (X11 only) and CEF
applications such as Spotify.

- Steam has no Wayland mode and, as of client build 1788652215, no longer
  honours `STEAM_FORCE_DESKTOPUI_SCALING` or `-forcedesktopscaling`; its
  interface scale is the persistent client setting under Settings >
  Accessibility > UI scale, which the user sets once. Do not shadow its
  desktop entry or wrap its launch for scaling.
- Spotify gets Wayland flags through a managed
  `~/.config/spotify-launcher.conf` (desktop profile). That file shadows
  `/etc/spotify-launcher.conf` entirely, so the managed copy is complete.
- MangoHud's default layout is linked to `~/.config/MangoHud/MangoHud.conf`
  (gaming profile); the overlay itself stays opt-in per game.

Do not bump the global `XCURSOR_SIZE` or add `GDK_SCALE` to compensate:
Wayland clients multiply those by the compositor scale themselves, and
`GDK_SCALE` only takes whole numbers.

`windowrules.lua` marks `steam_app_*` windows render-unfocused. A game
presents through the compositor, so a window on an off-screen workspace never
gets its buffers back, Present blocks, and the game's main thread stalls with
it (Cities: Skylines II loaded one prefab a minute that way, with no CPU,
disk, or network activity and DXVK's submit thread parked on a GPU sync
object). `misc.render_unfocused_fps` bounds the cost.

### Secret Service and keyring unlock

`gnome-keyring` is the D-Bus Secret Service behind `libsecret` (Slack, Bruno,
T3 Connect, and anything using Clerk-style token persistence). Automatic login
never supplies a password to `pam_gnome_keyring`, so a fresh install provisions
a passwordless `Default_keyring` through
`scripts/configure-default-keyring.sh`. LUKS is the at-rest protection for that
collection. The helper recognises only GNOME Keyring's plaintext key-file
format as passwordless and never overwrites an existing encrypted collection.

Seahorse is the lossless migration path for an older encrypted Login keyring:
change its password to empty, then re-run the installer. The helper detects the
converted plaintext collection and makes it the explicit default. The installer
stops before changing login/session management if the keyring is not ready;
there is no Hyprlock-specific PAM service or second boot password.

Electron applications only reach that keyring when Chromium's `os_crypt`
recognises the desktop. `XDG_CURRENT_DESKTOP=Hyprland` is unknown to it, so it
would select the `basic_text` backend, `safeStorage.isEncryptionAvailable()`
would be false, and Clerk-style logins (T3 Code) drop their tokens and 401.
`env.lua` therefore sets the legacy `GNOME_DESKTOP_SESSION_ID`, Chromium's last
fallback, which flips the backend to `gnome_libsecret` without touching
`XDG_CURRENT_DESKTOP`. Verify any change here with
`safeStorage.getSelectedStorageBackend()` under a scratch `electron` script
rather than by reasoning about it.

### Package placement

- `packages/base.txt` — required official repository packages, shared across all systems
- `packages/providers.txt` — required concrete providers for virtual dependencies
- `packages/aur.txt` — required exact AUR packages (installed via paru), shared
- `packages/profiles/<profile>.txt` — optional official packages
- `packages/profiles/<profile>.providers.txt` — optional concrete providers
- `packages/profiles/<profile>.aur.txt` — optional exact AUR packages
- `packages/capabilities/<capability>/packages.txt` — detected-hardware packages
- `packages/capabilities/<capability>/profiles/` — hardware additions to optional profiles
- Anything the bar shells out to at runtime belongs in the required manifests,
  never an optional profile: a core widget must not depend on a profile the
  user may have deselected
- Check with `pacman -Si <package>` before choosing a manifest; use `aur.txt`
  only when the exact package is absent from the configured repositories
- When pacman offers multiple implementations for a virtual dependency, record
  the concrete choice in the required or corresponding profile provider manifest

Installer choices live in `~/.config/blankweave/install.conf` as a deliberately
small `key=value` format. Never source this user-owned file. Extend
`scripts/installer-config.sh` with explicit parsing and validation when the
schema changes. Core and detected hardware packages are mandatory; optional
profiles are additive and deselection never implies package removal.

The other non-secret guided choices live in
`~/.config/blankweave/setup.conf`, parsed only by `scripts/setup-config.sh`.
Keep this separate from `install.conf` because setup selections such as the
initial theme are not ongoing package convergence policy. Setup seeds the chosen
theme once; ordinary updates must not force it back after the user switches
themes. Setup itself follows the same rule: it passes a theme and mode to the
apply only when `theme.json` is absent or the choice was changed in that
interactive run, so `setup --non-interactive` preserves the current selection.
Git keys are generated locally only when explicitly selected and are never
uploaded.

### Shell scripts

All scripts live in `defaults/shell/`, deployed to `~/.local/share/blankweave/shell/`. Referenced in configs via that path. `install.sh` runs `chmod +x` on all `*.sh` files.

### Quickshell modules

The default bar is three floating glass islands, in `defaults/quickshell/Bar/IslandsLayout.qml`.
The left and right `WidgetSection`s and the centre `ClockCenteredLayout` keep
their own layout; a `Components/BarIsland.qml` behind each hugs its span plus
`islandPadding` (the centre one covers clock and weather together, while the
clock itself stays centred). Islands sit `barInset` from the screen edges with
`barRadius` corners; these, like `popupGap`, are design tokens. The bar surface
and its exclusive zone span the inset plus `barHeight`, and the input mask is
the edge strip plus each island's column of that band, so the gaps between
islands pass clicks through while `BarHitGeometry` still reaches the screen edge.
Widgets with their own mouse handling, such as the workspace buttons, extend
their hit areas by `bar.edgeReach` instead, so pushing the pointer against the
edge still selects them. Widget states are pills nested in the island
(radius `barRadius` less the island's vertical padding): `surfaceHover` and
`surfacePressed` for pointer feedback, `accentSurface` for an open panel, and a
single `accentSurface` pill that slides to the workspace showing on the monitor.
Each feature is an internal QML module under `defaults/quickshell/Modules/`.
Reusable presentation lives under `Components/`, and process-backed data goes
through `Services/ScriptPoller.qml`.

Bar position and visibility are shared shell preferences exposed in the system
overview panel. The bar can anchor to either vertical screen edge. Every
`ControlPopup` and tooltip must flip its anchor and gravity with that edge and
float `popupGap` from the islands; above a bottom bar, where a negative anchor
rect is not allowed, the popup keeps that gap as a transparent margin outside
its input mask. Bar-edge indicators must face the desktop. The fullscreen policy follows
`Hyprland.monitorFor(screen).activeWorkspace.hasFullscreen`, so each monitor
reacts to its own workspace. Auto-hide always uses a zero exclusive zone to
avoid moving tiled windows during reveal; fullscreen hide releases its zone only
while fullscreen is active. Both leave an invisible two-pixel input strip at the
selected edge, separate from the painted bar. The input region follows the slide
animation while the painted bar moves completely offscreen and fades with its
visible height, preventing its accent border from lingering at the edge. Reveal
eases out and concealment eases in. An open control popup holds the bar visible
until it closes. The bar is always on the overlay layer, so the
always-visible policy and both reveal strips remain above a fullscreen client.
Never switch the layer on demand: the change waits for the surface's next
frame, which Hyprland withholds from a `top` layer under a fullscreen client.
Hover that holds the bar out is read from the content as well as the strip,
because a widget sliding under the pointer takes it from the strip.

The bar has two styles, `bar.style` in `shell.json` (`islands`, the default, or
`frame`). `Bar.qml` owns the surface, visibility, input mask, holds, and tooltip
for both and loads `Bar/IslandsLayout.qml` or `Bar/FrameLayout.qml` into its
band; a layout supplies `leftSpan`, `centerSpan`, `rightSpan`, and
`hitBounds(target)`. The frame is a margin of `theme.frameHeight` with no
islands: `FramePlaces` on the left (a miniature of this display's windows, then
the numbered workspaces with the active one filled in `accentBright`), the
clock, and one `LiveSlot` at the end. Every bar widget is still loaded there, at zero
opacity rather than invisible, because the widgets feed the live slot and anchor
the panels that keys open; the controls appear under the pointer or while a
panel is open, and what the slot shows is frozen meanwhile so nothing moves. A
widget reports to the slot through `WidgetFrame.live` (`{kind, text}`), and
`Services/FrameModel.js` owns the kinds, their order, and their level; a widget
that sets `attention` must set `live` too, and a stale reading never counts.
A running activity has no card in the frame, because the slot shows it; its
result still gets one. Pinned windows follow every workspace, so they are
neither work nor part of the miniature (`FrameModel.occupied`).
The low-battery warning, OSD, dictation transcript, and notification cards keep
their own toasts in both styles. `Services/WindowMap.qml`, one instance on
`ShellRoot`, refreshes window positions once per burst of compositor events and
never polls; Hyprland sends no event for a resize, so the miniature catches up
with the next one. `Bar/FrameCanvas.qml` (`blankweave-canvas`, on the bottom
layer, without input) covers the wallpaper with the canvas colour while the
display's workspace has windows, and the margin turns from canvas to the bar's
glass when it has none. `Services/Workspaces.js` builds the workspace dispatch
for both styles. `Services/Contexts.qml`, one instance on `ShellRoot`, says what
every workspace is called, in both styles; `ContextModel.js` holds the rules. A
typed name (`workspaceNames` in `shell.json`) wins, then a suggestion from the
windows, then the number. A project is read only from applications known to keep
it in a fixed place in their title, never from any other title: a browser's may
be private and changes constantly. A suggestion holds while any window it came
from remains, except that a project replaces an application's name; suggestions
are never saved, are cut to their first word (`SHORT_NAMES` holds the few
applications whose first word says little), and are drawn in `textMuted`. The
frame shows names beside their numbers when space allows. On narrow displays
or with many names, the active name follows the buttons so a focus change
keeps every button in place. The miniature before them has a fixed slot the
shape of the screen: windows beyond its edges shrink to fit, and an empty
workspace leaves the screen's outline. Its focused window is `textMuted`, so the
active workspace is the only accent in the row. `Bar/ContextMap.qml` is the
overview, with still window pictures taken when it opens. `ContextsPanel`
(panel id `contexts`, `Super+Ctrl+W`) holds it with the name field, and
`ContextsPeek` shows it under a pointer resting on the frame's workspaces, without a
grab and never beside an open panel. `ContextsProvider` lists named workspaces
in the launcher. `tests/frame.sh` runs the real bar offscreen against
`tests/fixtures/hyprland-ipc.py`; layer order, blur, and pointer reveal need a
live compositor.

Bar icons share one optical size, `theme.barIconSize` — every glyph and mark
carries about 15.8px of ink on its long axis. A Nerd Font glyph fills roughly
7/8 of its em box and a vector mark 5/6 of its keyline, which is why the frame
defaults to `barIconSize` for glyphs and `barIconSize + 1` for marks. Glyphs
that deviate from that fill (the volume, power, and window marks run small; the
brightness and network marks run large) correct with `iconPixelSize`; measure
the rendered ink before adding one, and never move `barIconSize` itself to fix a
single widget. `theme.iconSize` remains the smaller size used inside panels.

`WidgetFrame.iconImage` is the one exception to the bar's monochrome language:
it draws icon-theme artwork for a specific application, resolved through
`DesktopEntries` and `Quickshell.iconPath(name, true)`. Use it only where the
widget is about one identifiable app, and always keep a glyph fallback for when
nothing resolves.

The shell's floating surfaces are glass. `Components/GlassSurface.qml` is a
`ThemeSurface` with a short sheen along its top edge, and Hyprland blurs what
shows through it via the layer rules in `windowrules.lua` (`blankweave-bar`
with `blur_popups`, covering control panels and tooltips,
`blankweave-launcher`, and one rule per toast namespace: OSD, low battery,
welcome, the dictation transcript, notifications, and the shortcut legend). Glass adds no colour tokens: the tint is the palette's
surface colour, so its alpha is the theme's translucency, and an opaque
palette such as high contrast is solid and drops the sheen. Those rules set
`ignore_alpha`; a glass tint must stay above it, and anything meant to remain
unblurred, such as a soft shadow, below it. Use `GlassSurface` for new floating
shell surfaces, with its own exact layer rule. The Settings window is an
ordinary opaque surface.

Vector artwork lives in `Assets/marks.js` as tokenised SVG templates and is
drawn through `Components/VectorMark.qml`, which resolves `{fg}` to the caller's
foreground and `{accent}` to the accent detail. Marks are drawn to a shared
keyline — ink centred in the 24-unit viewBox, spanning 20 units on the long
axis — so a mark's rendered size is its optical size. A mark therefore follows the
theme and a widget's active state exactly like an icon-font glyph; never add a
per-theme image file or build an image source by hand. Because marks now honour
`foreground`, a widget's `active` must mean the panel is open or the state is
genuinely transient — a steady-state condition such as "the daemon is running"
would leave the mark permanently accented.

A bar entry's `attention` (critical red) is reserved for faults and
conditions that need the user: low battery, thermal or memory pressure, an
enabled service that is unavailable, required sign-in, queued notifications,
low agent allowance. A state the user chose — muted, radio off, VPN
disconnected, Do Not Disturb — is carried by its glyph or mark and never by
`attention`; charging and "a device is connected" never set `active`; waiting
pull-request reviews are the count beside the Git mark. The one deliberate
exception is dictation: a live microphone stays red while recording.

Widget input areas are larger than what is painted: each reaches the screen
edge the bar sits on and splits the gap with its neighbours without overlap,
and the first and last entries own the corners, so a throw to the edge always
lands on a widget (`Components/BarHitGeometry.js`). Painted geometry and
popup and tooltip anchors are unchanged, and the areas travel with a
concealed bar so the two-pixel reveal strip keeps working. `WidgetFrame`
turns wheel input into signed steps: it accumulates vertical `angleDelta`
to 120 units, carries the remainder, honours `inverted`, ignores
horizontal-only events, and resets on pointer exit or after 250 ms, so a
touchpad and a wheel move a value at the same rate and a sideways swipe does
nothing. Bar volume moves in 5% steps to a 100% maximum, slider included,
matching the media keys; a level another tool set above 100% is shown
truthfully, cannot be raised from the bar, and lowers normally.

Volume, mute, microphone mute, and brightness have one implementation: the
keys call the `blankweave` IPC methods `volume(action)`, `micMute()`, and
`brightness(action)`, which go through `AudioService` and the focused
monitor's `DisplayBrightness` with the same step and cap as the bar. Each
binding keeps a silent shell fallback (`... || wpctl ...`, `... ||
brightness.sh ...`) so a key still works when the shell is down.
`Services/OsdService.qml` owns the feedback for those intents and is driven
by intent only: a key or a bar scroll shows it, a change made by another
application does not, and an open bar panel of the same kind suppresses it
because the slider is the feedback. Raising the volume unmutes.
`BrightnessRouter` reuses the focused screen's registered
`DisplayBrightness` instance and otherwise caches one without steady
polling; the requested level shows immediately while the coalesced write and
readback complete. `OsdToast` is a pointer-transparent, unfocused overlay at
bottom centre whose 1.5-second lifetime restarts on each step. Only one
transient toast shows at a time, in the order battery warning, welcome
card, dictation, OSD; a suppressed OSD intent is dropped, never replayed.
That order has one owner, `Services/LiveQueue.qml` on `ShellRoot`: each
source reports whether it has something to show and asks `waits(kind)`
whether anything ahead of it does. Add a transient toast by giving it a
place in `order`, never by teaching the other toasts about it. Volume and
brightness feedback is never a notification.

Every bar panel opens and works from the keyboard. Widgets declare a stable
`ControlPopup.panelId` and register with one `Launcher/PanelSession.qml` on
`ShellRoot` (focused-output selection and hotplug fallback as for the
launcher); the `panel(id)` IPC method toggles one, closes any other panel
and the launcher, and reveals a concealed bar, and an unknown or unavailable
id is a no-op. `power()` routes through the same session. `Super+Ctrl+A`,
`N`, `B`, `I`, `D`, and `W` open audio, network, Bluetooth, notifications,
display, and the workspace overview; the rest are reachable by IPC, and none is `locked`. Inside a panel
the shared `PanelNavigation.js` and `ControlMouseArea.qml` give every
primitive focus, a pressed state, and Enter/Space activation: Tab and
Shift+Tab walk the controls, Up/Down move between rows, Home/End jump to the
ends, Left/Right adjust a slider, switch tabs, or move between adjacent
controls, text fields keep their editing keys, and Escape closes an inline
editor before the panel. A keyboard open focuses the first control; a mouse
open shows no ring until a key is pressed. Scanned rows keep focus by their
snapshot identity and refuse an activation if the item changed under the
key. `Components/FocusRing.qml` is the one focus indicator for the bar and
the Settings controls: an inset outline with corner marks in
`Theme.focusIndicator`, never colour alone and never animated, held to 3:1
by `tests/theme_contrast.py`.

Every `ControlPanelHeader.actions` entry needs an `id` and a human `label`,
shown as its hover and keyboard-focus tooltip and exposed as its accessible
name; `tests/header_actions_test.py` scans the modules for unlabelled
actions. A control that turns the feature itself on or off (Wi-Fi,
Bluetooth, Tailscale, Do Not Disturb) is `kind: "switch"` with a
backend-owned `checked`, drawn with the `SettingsSwitch` look, and bound to
the widget's `pending` state so it cannot be activated twice. A close or X
glyph only ever closes something. Bar widgets declare their gestures through
`WidgetFrame.rightClickHint` and `scrollHint`, and the tooltip ends with one
generated line (`Right-click: mute · Scroll: adjust volume`) that is omitted
when neither applies, so a tooltip never misstates what a gesture does.

A panel never outgrows the screen: `ControlPopup` caps its height at the
screen height minus the bar and a margin and scrolls its content in
`PanelViewport` with a visible scrollbar, and keyboard focus scrolls into
view; a panel that fits is unchanged. The display panel stays available
when brightness cannot be read, because it also owns the theme toggle and
the layout controls: that screen's row says so in place of its slider, the
bar shows a level-free mark, and scrolling does nothing. Display names come
from the EDID; never special-case a model. The six system controls in the
right section (display, audio, Bluetooth, network, notifications, battery)
are vector marks with one per state; keep the body of a mark the same size
across its states so the icon does not jump when the level changes.
Explicit animations take their duration from `theme.motionDuration`, label
widths follow the text scale, and palette literals live only in
`Theme.qml`; `tests/quickshell-style.sh` scans for all three. Panel copy is
sentence case at normal tracking: panel titles, section labels, tabs, and
value captions alike. Acronyms (CPU, GPU, DNS) and names (GitHub,
IdeaProjects) keep their own casing, and data such as display names, app
names, dates, and places is shown as it is, never forced to capitals.

`Components/ControlPopup.qml` provides the anchored, keyboard-dismissible panel
surface used by interactive status widgets. `ControlSlider.qml` provides the
shared angular slider treatment. Interactive panels compose
`ControlPanelHeader`, `ControlValueRow`, `ControlDivider`,
`ControlSectionLabel`, and `ControlAction`; extend those primitives instead of
recreating panel headers, value rows, section labels, or footer actions inside
individual widgets. `ControlTabs.qml` provides the panel-level tab strip with
optional per-tab badge counts; use it when a widget owns two peer views with
independent refresh semantics, not to separate sections of one view. Widget-wide controls belong in `ControlPanelHeader.actions`;
reserve `ControlAction` footer rows for secondary navigation. The audio widget
shares the shell's `AudioService` with Settings. `AudioOutput` derives live
output state from PipeWire's logical default sink and discovers audio outputs
at runtime; never encode host card IDs or device names. Bind nodes through
`PwObjectTracker` before using volume/mute, and disable writes until channel
volumes arrive. Device preference is a request: show the actual default and
explain when it differs from the preferred one. Delegates keep primitive rows
and resolve the live node for each action. Freeze menu rows through activation
so hotplug cannot retarget an open choice. `AudioVolumeControl` captures the
output generation during a drag, preventing a disconnect or default-device
change from applying that gesture to another device. PipeWire/WirePlumber own
volume, mute, and preference persistence; do not add a competing config file.
`tests/qml/tst_sound.qml` covers selection, hotplug, external changes, connection
loss, and gesture cancellation without touching the developer's audio server.
`AudioInput`, owned by the same `AudioService`, applies those safeguards to the
logical default source. Both input and output implement `setVolume` for the
shared slider. `SettingsWindow` activates the native `PwNodePeakMonitor` only
while the input controls are shown, excluding minimized windows and searches
that show another page. Muting, losing, or switching the input releases the
old monitor; never save microphone samples. Native peak values are measured
before software gain, so do not multiply them by the volume setting or present
them as a recording test. `tests/qml/tst_sound_input.qml` covers microphone
writes and meter state, and the native-window fixture checks visibility scope.

A choice the user makes inside a widget's own bar entry, such as the clock's
right-click representation, is a preference and must survive a restart.
`Services/ShellPreferences.qml` owns those: it reads and writes
`~/.config/blankweave/shell.json` through a `FileView` and a `JsonAdapter`, is
instantiated once in `shell.qml`, and is reached from a widget as
`bar.shell.preferences`. Declare a new preference in that adapter's schema —
anything absent from it is dropped the next time the file is written — and never
open a second `FileView` over the same path, because the two would race.
Widget configuration with a real schema and network work behind it keeps its own
file and its own script instead, the way the weather location lives in
`~/.config/blankweave/weather.json` and is written only by `weather-status.sh`, so
every file has exactly one writer. A persisted preference is still a
steady state, so it changes a widget's form, never its `active` accent.

`ShellPreferences` also declares `timeFormat` (`auto`, `12h`, `24h`) and
`temperatureUnit` (`auto`, `celsius`, `fahrenheit`). `auto` resolves once
from the session locale. Every time of day and temperature the shell shows
goes through its `formatTime` and `temperature` methods
(`Components/LocaleFormats.js`), so the bar clock, its tooltip and panel, and
the weather views cannot disagree; weather data stays Celsius and ISO and is
converted only for display. Hyprlock follows the same preference: its
clock is the built-in `$TIME` or `$TIME12`, chosen when `theme-apply.sh`
renders `hyprlock-theme.conf` from a read-only look at `shell.json`
(`shell/lock-format.py`), with `auto` resolved by the same Qt locale rule.
The lock theme is re-rendered at shell startup, after a preference save, and
on theme apply; a lock screen that is already up keeps its format until the
next lock. Its font families come from the resolved typography tokens.
Hyprlock 0.9 has no date or Caps Lock variable, so the date label polls
`date` once a minute and the "Caps Lock is on" label polls
`shell/lock-caps.sh` every two seconds; keep both to a single light command,
because they run on every monitor for as long as the screen is locked.

The rightmost power control is a native panel. Lock and suspend are immediate;
logout, reboot, and shutdown require a second confirmation click and must clear
their armed state whenever the panel closes. `Super+Escape` and the power key
(`XF86PowerOff`) toggle it through the `power` IPC method; nothing binds a key
straight to `uwsm stop`, because under tty1 automatic sign-in that restarts
the session empty and discards unsaved work. The invocation state is a second
`LauncherSession` on `ShellRoot` (`powerMenu`), so the panel opens on the
focused monitor and follows the same hotplug fallback; a bar click routes
through that state too. Arrows and Tab move between actions, Enter activates,
Escape closes. The session-exit action reads `/etc/blankweave/signin.conf` and
is labelled "Restart session" unless the saved policy is password sign-in.

`scripts/configure-logind-power-key.sh` owns only
`/etc/systemd/logind.conf.d/50-blankweave.conf` (`HandlePowerKey=ignore`,
`HandlePowerKeyLongPress=poweroff`) so a brushed power key reaches the
compositor instead of shutting down. It signals logind with SIGHUP when the
file changes and never restarts it, which could end the graphical session.
Doctor warns, without elevation, when the merged policy is not `ignore`.

Brightness is also runtime-selected: internal eDP/LVDS/DSI panels use
`brightnessctl`, while external displays use DDC/CI VCP `0x10`. Pass the
Quickshell screen's DRM connector to `brightness.sh`; it resolves and caches the
corresponding I²C bus because `/dev/i2c-*` numbering is not stable. Each screen's
state lives in a `Services/DisplayBrightness.qml` instance: the bar entry and
scroll gesture are about the screen the bar is drawn on and keep that instance
polling, while the panel lists every screen and instantiates the others with
`active` bound to the panel being open, so a closed bar never spends DDC/CI
round-trips on displays it is not showing. `Quickshell.screens` changes on
hotplug and a bar's `screen` is cleared before the bar is destroyed, so guard
against a null screen in anything derived from it. The display panel also owns
the global dark/light toggle as an inline header action.

Bluetooth uses one shell-owned `BluetoothService` and Quickshell's native BlueZ
model for live state, but device rows
must contain primitive snapshots rather than `BluetoothDevice` objects because
discovery can invalidate those objects while delegates are incubating. Resolve
actions back to a live device by its BlueZ path and adapter. Discovery is shared
by requesting views and must stop after the last closes, including delayed
start replies, so scanning cannot degrade Bluetooth audio. Power
changes go through `bluetooth-power.sh` for rfkill persistence, and successful
audio-device connections become the preferred PipeWire output.
`bluetooth-action.py` performs device-scoped D-Bus actions and reports results
instead of swallowing failures. Its temporary pairing agent serves only the
requested device and BlueZ sender; it never becomes the system default agent.
Pairing prompts and replies use JSON over stdout/stdin, with request identities
to reject stale replies. Closing the originating view cancels pairing. Keep
tests on a private D-Bus with fake BlueZ, or inject native fixture providers;
never pair, remove, power off, or disconnect a real device during validation.

Network controls share one `NetworkWifi` service owned by `shell.qml`, backed
by Quickshell's native NetworkManager model. As with
Bluetooth discovery, Wi-Fi scan results must be copied into primitive rows and
actions resolved back to live network objects by SSID, because scan churn can
invalidate wrapper objects during delegate creation. Settings actions capture
adapter, SSID, and security together and re-resolve that identity before use.
Scanning is requested by each open bar panel and the visible, non-minimized
Network Settings page; release only that view's request on close, and stop
scanning when the final owner leaves. Keep passphrases out of process
arguments; the enterprise helper accepts secrets only through stdin. The same
widget must gracefully collapse to wired connection details on machines with no
Wi-Fi hardware. Public-address lookups run only when the panel is opened and
are cached until the active interface changes. DNS choices modify only the
active NetworkManager connection and must never replace ISP/DHCP DNS unless the
user explicitly selects a provider.

Ethernet and DNS use the shell-owned `NetworkConnections` backend shared by
Settings and the bar. Poll only while a requesting view is open. Its
`network-connections.py` helper captures the NetworkManager owner, device path,
interface, active-connection path, and UUID; revalidate those before every
mutation so hotplug, reconnects, or daemon restarts cannot retarget a click.
Ethernet activates an explicitly selected compatible profile, or creates an
automatic DHCP profile only when none exists. Disconnect addresses the captured
activation. Never request connection secrets. DNS persistence uses nmcli's
partial update; live application patches only DNS in `GetAppliedConnection`
with its version guard and preserves external addresses. Read back both saved
and applied DNS. On live failure, report that the profile was saved but needs
reconnection; never silently reconnect it. Disabled IP families stay untouched.
Network UI tests use an injected helper, and helper tests mock the bus and
nmcli. Never change host DNS or real connections for validation.

`WirelessControls` owns airplane and hotspot operations. It serializes them with
Wi-Fi, Bluetooth, and connection actions; native Wi-Fi scanning stops in AP mode.
`wireless-controls.py` snapshots rfkill blocks and Bluetooth power before blocking
radios, keeps restoration data after partial failure, and restores by radio
name/type and Bluetooth address rather than a reused rfkill index. Hardware
blocks remain visible. A radio enabled elsewhere is shown as an override, never
silently presented as blocked. Status is read-only.
Hotspots use `AddAndActivateConnection2` with volatile persistence, autoconnect
disabled, WPA2/CCMP, and IPv4 sharing. Require AP/RSN/CCMP support and the mandatory
dnsmasq/nftables dependencies. Capture and recheck adapter and activation identity;
require explicit confirmation before replacing an active Wi-Fi connection. Pass
passwords only on stdin and D-Bus, clear fields on submit/close/device change, and
never request or display saved secrets. Stop only the captured Blankweave-owned
hotspot; failed-start cleanup touches only the profile created by that request.
All radio/hotspot mutation tests use mocks or an injected helper. Never run a
real rfkill mutation or start a real access point while validating this slice.

`wifi-profiles.py` lists saved Wi-Fi profiles through NetworkManager's D-Bus
settings API using `busctl` JSON, including profiles without a nearby access
point. Never request secrets for this list. Forget by UUID after rechecking the
connection type and active state, with explicit confirmation in Settings.
Native Wi-Fi tests inject fake providers and profile helpers; never toggle the
host radio, disconnect a real network, or delete a real profile during tests.

The Git widget lists repositories under `~/IdeaProjects` and the pull requests
attached to the signed-in GitHub account. The two concerns stay in separate
scripts because they have different costs: `git-repos.sh` is local-only and may
be re-run freely while the panel is open, whereas `git-prs.sh` spends GitHub
search requests and therefore caches to
`${XDG_CACHE_HOME:-~/.cache}/blankweave/`, serves the cache until it ages out,
falls back to stale results when the network fails, and guards every `gh` call
with `timeout`. Pull requests are searched account-wide (authored plus
review-requested), so rows are cross-referenced against the local scan by
`owner/name` to decide whether an IDE action is offered. Authentication is
delegated entirely to `gh`; never read or pass a token yourself. Poll the pull
request script slowly while the panel is closed so the review badge stays live
without burning the search budget. Cache files are keyed by the active GitHub
host and login so switching `gh` accounts cannot reuse another account's data.
Only offer the IntelliJ project action when `git-repos.sh` reports that `idea`
is available; otherwise use the required `xdg-open` fallback.

`Services/AgentUsage.qml` owns one collector for all screens. The Python helper
`agent-usage.py` reads Codex's app-server account/rate-limit RPCs without starting
a conversation or reading tokens. Provider checks have a five-minute cache and
a nonblocking lock; manual refresh has a 15-second floor. Keep window durations
provider-driven, missing values unknown, and expired windows awaiting an update.
Stale values must never trigger the low-allowance indicator. Old Codex usage may
survive a network error only after verifying the same account is still active.
Claude uses the experimental stream-JSON `get_usage` control request with
`skip_behaviors`, safe mode, no tools/MCP servers, and no session persistence.
Never send a user message or touch status-line settings. Prefer named server
`limits` rows, with legacy windows and `model_scoped` as fallbacks; retain both
All models and Fable-only weekly limits without duplicating them. Max 5×/20×
comes from non-secret `.claude.json` profile metadata only when its email and
organization match the CLI's current login. Unknown tiers remain Max. Cache
only quota fields and hashed account identity, never session content or credentials.
The helper uses standard-library Python from the mandatory base manifest; neither
agent is a required dependency. Tests live in `tests/agent_usage_test.py` and run
through `tests/agent-usage.sh` in the existing validation workflow.

Workspaces follow focus rather than belonging to a monitor. `Super+N` and a
click in the bar dispatch `hl.dsp.focus({ workspace = N, on_current_monitor = true })`,
which brings workspace N to the focused monitor and swaps out whatever it was
showing, so any workspace can be pulled to any screen. Repeating the press
while N is already showing on the focused monitor dispatches
`hl.dsp.workspace.move({ monitor = "+1" })` instead, sending it on to the next
monitor with focus following, so repeated presses cycle a workspace through
the displays; the keybinding is a Lua function (`summon_workspace` in
`keybindings.lua`) and the bar mirrors that logic in `Services/Workspaces.js`,
so keep the two in step. In Frame, clicking the highlighted number or its
miniature opens the workspace overview. Both styles use `Workspaces.ids` for
the numbered buttons. Each bar starts with placeholders 1–5 and adds existing
ids 6–10 on its monitor (or with no monitor name), omitting any workspace assigned to
another monitor whether visible or not, and all ids outside 1–10. Under the Lua
config, `hyprctl dispatch` takes Lua and the
Hyprlang dispatcher names are rejected; the Lua option table is not validated,
so confirm a new option behaviourally (a headless output plus
`hyprctl workspaces -j`) rather than trusting an "ok".

Compositor animations use one non-overshooting `easeOut` curve at 200–250 ms
with a 96% window pop-in; `animations.lua` also sets
`ecosystem.no_update_news` and `no_donation_nag`. Every Blankweave layer
namespace has an exact, anchored `no_anim` rule, so shell surfaces animate
only through QML and `design.motion`; `tests/hyprland-motion.py` derives the
namespace list from the QML, so a new layer surface without a rule fails.
Saved accessibility preferences still load after these defaults.

`monitor-layout.sh lid closed|open|startup|reconcile` handles a docked
laptop under the monitor writer lock. Closing the lid disables the internal
panel (eDP/LVDS/DSI) only while an external output is enabled; opening it
restores mode, scale, position, rotation, mirroring, and colour assignment
from a snapshot. Lid state and that snapshot are runtime-only, under
`$XDG_RUNTIME_DIR`, and never reach `monitors.json`, saved setups, or
`monitors.lua`. The session must never be left with no output: unplugging
the last external display while closed re-enables the panel through hotplug
reconciliation. A pending mode preview defers lid changes until keep or
revert, and layout edits and setup saves refuse while the panel is hidden.
The locked lid-switch bindings exist only with the internal-display
capability; startup reads the ACPI lid state. Test with the isolated
compositor fixture (`tests/monitor_lid_test.py`), never real outputs.

Window controls: `Super+F` fullscreen, `Super+Shift+F` maximize (keeps the
bar), `Super+Shift+arrows` move the window and cross to the neighbouring
monitor at an edge, `Super+Alt+arrows` resize and repeat, `Super+E` opens
files. `Super+left drag` moves and `Super+right drag` or `Super+Shift+left
drag` resizes; those pointer gestures carry stable descriptions but stay
outside the shortcut catalog, because the Settings editor accepts keyboard
keysyms only. `windowrules.lua` floats and centres utility windows
(pavucontrol, Blueman, the portal file choosers, the polkit agent, and the
Blankweave Settings window, matched by class and title) so they never
re-tile the workspace, and floats Picture-in-Picture pinned in a corner
without initial focus. The Lua option table is not validated, so a parser
pass does not prove behaviour: when the live compositor may not be touched,
record each new binding and rule as a manual check instead.

Holding `Super` by itself shows the shortcut legend. The timing lives in the
compositor (`hypr/legend.lua`), because only it sees keys. A `long_press`
binding on bare `Super_L` and `Super_R` fires after the keyboard repeat delay
only when nothing else was pressed in between, so a chord or a `Super`+drag
cancels it, and it does not consume the key: applications still receive
`Super`. Hyprland never runs a modifier's release binding after a chord or a
drag, so hiding cannot be a binding; one `input.keyboard.key` listener sends
`release` on the next key event while the legend is waiting or showing. That
listener runs on every key event, so it must stay a flag test and never read
which key it was called for. The repeat delay can be set as low as 100 ms,
so a one-shot `hl.timer` tops the wait up to 600 ms; a one-shot timer is
spent once it fires and each wait creates a new one. A mouse button
is not a key event, so `non_consuming` bindings on the three drag gestures
take the legend down when a drag starts under it, and the gestures still run;
keep that list equal to the one in `keybindings.lua`. All of these bindings
are fixed and stay out of the shortcut catalog, and `hyprland.lua` loads the file
through `pcall` so a compositor without those hooks keeps its keys. The
shell only answers the `legend(hold|release)` IPC method; the actions are not
`show` and `hide` because `qs ipc call` takes a trailing `show` for its own
subcommand and never makes the call.
`Services/LegendState.qml` holds the state and is pure; `LegendService` adds
the catalog and `hyprctl -j binds`, read at start and on each show, never
polled. `Services/LegendModel.js` derives the sheet: every catalog action
whose live binding includes Super, with the direction and workspace families
folded into one row each while they stay uniform, and the pointer gestures.
An action moved off Super or left unbound is omitted rather than shown with
a key it lost. `Modules/LegendOverlay.qml` draws it centred on the display
that was focused when it opened, with no keyboard focus and an empty input
mask, so the chord or drag that follows reaches the desktop. It does not
show while the launcher or a bar panel is open or when `shortcutLegend` is
off in `shell.json` (Settings › Input & Accessibility), and a 60-second
watchdog covers a `release` that never arrives, such as a configuration reload
mid-hold. The binding semantics were confirmed on a live compositor with
synthetic input; `tests/legend.sh` runs the Lua against stubs, so check them
behaviourally again when a Hyprland upgrade touches bindings.

`shell/screenshot.sh screen|region|window` owns captures. It writes the PNG
under the Pictures directory's `Screenshots` folder first and only then
copies it as `image/png`, so a cancelled selection or failed capture leaves
both the folder and the clipboard untouched; never pipe `grim` into
`wl-copy`. `screen` takes the focused output only, and `region` seeds
`slurp` with the visible windows so one gesture drags a region or clicks a
window. Its notification is transient, carries the image, opens the file as
the default action, offers Annotate (`satty`), and waits for an action for a
bounded time. `tests/screenshot.sh` stubs every capture tool.

Monitor arrangement and scaling are display-panel choices, persisted by
`defaults/shell/monitor-layout.sh`, the sole writer of
`~/.config/blankweave/monitors.json` (source of truth) and of the
`~/.config/blankweave/monitors.lua` rules generated from it. Entries are keyed by
EDID description and emitted as `desc:` rules — connector names such as
`DP-3` change with the port or dock. Position-only entries freeze the monitor's
current scale so moving it never resizes anything; `scaleExplicit` distinguishes
that snapshot from a scale the user selected. The panel offers Hyprland's
PPI-derived `auto` setting and a curated set of fractional values filtered to
those that divide the active physical resolution into whole logical pixels.
Hyprland keeps scales on a 1/120 grid, so that filter (`scale_jq`, shared by
status, `set-scale`, and mode previews) counts grid steps rather than dividing
by a decimal; this is what admits thirds such as 4/3. Thirds are stored and
offered as six-decimal values (`1.333333`, `1.666667`), `monitor-setups.py`
normalises the 32-bit float Hyprland reports (`1.3333334`) to the same value,
and the panels label them 133% and 1.33×. Do not compare scales by dividing
the resolution by a rounded decimal.
Scaling is available for every display and remains independent of position.
Positions are Hyprland's relative
`auto-left|right|up|down`, applied live with `hyprctl eval` and again on every
start because the generated `hyprland.lua` loads the file after the host's
`monitors.lua`. Only external displays get the position control; the internal
panel is what they are placed against, so `DisplayBrightness` names it "Built-in
display" and the panel's section label says what the position is relative to.

The right section is grouped into process-aware application indicators,
icon-only system controls, and hardware metrics plus power. Optional features
remain present in the universal Quickshell tree but derive visibility from the
strict installer config. Voice dictation is the reference: `Services/Voxtype.qml`
owns its single status watcher and `VoxtypeWidget.qml` consumes that shared
state on every screen. Settings also consumes that same instance: do not start a
second status follower. `Voxtype.record` and `restart` serialize bar/Settings
actions, gate restart on a stopped or confirmed-idle daemon, and require state
confirmation after command success. Treat streaming as busy. Settings recording
uses `voxtype-record.sh start-clipboard` so it cannot type into its own search
field; retain the helper's delivery metadata and disable auto-submit for that
recording. Model/device/shortcut readouts must not imply editable controls or
create another configuration writer. Test actions against the isolated voice
fixture in `tests/settings.sh`, never the developer's daemon.

`Services/ActiveWindow.qml` owns one focus listener and one startup
`hyprctl -j activewindow` query per shell. Bars consume it through
`bar.shell.activeWindow`; never seed focus from Quickshell's cached
`Hyprland.activeToplevel` alone, which can retain a window after an empty focus
event. New focus events invalidate pending startup results. Window addresses
are compared as strings, not JavaScript numbers. `tests/active-window.sh`
covers widget recreation, shell initialization, and startup/event races without
contacting the running compositor.

Process-backed data is collected once per shell, not once per bar: widgets
hold a process-free `SharedPoller` subscription to `bar.shell.pollers`, and
the single `PollerService` in `shell.qml` runs one `ScriptPoller` per data
key at the fastest interval any requesting view asks for, stopping when the
last view goes away. Keep panel-open demand and the Git widget's search
budget when adding one. `ScriptPoller` runs `bash -c`, never a login shell
(a profile that prints would corrupt the JSON), with the session `PATH` plus
`~/.local/bin` and `BASH_ENV` disabled, and bounds every run with `timeout`
on the process group; give a helper that legitimately samples for longer an
explicit timeout. A run that times out, fails, or returns unparsable output
marks the data `stale`: the last value stays, drawn in muted text with a
"Last updated" tooltip line, never in `attention`, and the next good result
restores it. Widgets declare what they read in `WidgetFrame.dataSources`.

Process-backed modules (CPU, GPU, memory, network) use scripts that output JSON:

```json
{"text":"7","tooltip":"GPU: 7%\nTemp: 44°C\nVRAM: 1.4/32 GB"}
```

`MetricWidget.qml` reads the `text` and `tooltip` fields. The CPU, GPU, and
memory widgets set `WidgetFrame.gaugeEnabled` and `gauge` (the reading as
0–1), which draws their mark inside `Components/RingGauge.qml` in place of a
percentage label: the ring fills clockwise in the mark's accent detail, so it
follows active, attention, and stale exactly as the mark does. The exact
figure lives in the tooltip's first line and in the panel, so every metric
script's tooltip must state its percentage. An unavailable reading (GPU
telemetry without utilization) is `-1`, the empty ring, never a zero. See `gpu-usage.sh`,
`cpu-usage.sh`, and `memory-usage.sh` as references. Prefer native Quickshell
services for reactive state such as Hyprland workspaces, PipeWire, Bluetooth,
and UPower.

### Launcher

`Launcher/ApplicationLauncher.qml` is the only launcher; Fuzzel was removed on
2026-09-02 and there is no dmenu in the rice. It is a layer-shell overlay with
exclusive keyboard focus, one instance in `shell.qml` that moves to the
focused monitor through its `LauncherSession`. It carries two peer views selected
through `Components/ControlTabs.qml`: applications, ranked from
`DesktopEntries` with a favourites order ahead of an empty query, and clipboard
history, read from `cliphist list` once per open. `Ctrl+Tab` cycles the views
from the keyboard, so the tab strip is never the only way to reach one; plain
`Tab` still steps the selection. The bar has no launcher
button — `Super+Space` and `Super+Shift+V` are the entry points, and both go
through the `blankweave` IPC handler (`launcher`, `clipboard`; `power` and
`settings` live beside them) rather than
spawning anything.

A desktop entry marked `runInTerminal` is launched detached in Ghostty with
`-e` (`Launcher/Launch.js`), using `DesktopEntry.command`, Quickshell's parsed
argument vector, and the entry's working directory; `execute()` runs such an
entry with no terminal attached, so it would do nothing visible. Never
rebuild a shell string from `execString`. Other entries keep `execute()`.

Both clipboard watchers store through `shell/clipboard-store.sh`, which
skips anything the source marked sensitive (`CLIPBOARD_STATE=sensitive` or
the `x-kde-passwordManagerHint` type with value `secret`) and otherwise
hands stdin straight to `cliphist store` without reading, writing, or
logging it. In the clipboard view, Delete or Shift+Delete removes the
selected entry, only while the query cursor sits at the end with nothing
selected, and Clear history arms first and names the entry count. Both pass
ids as arguments and update from the completed command, and a reload keeps
the previous list on screen until the new one arrives.

Every row comes from a provider, a `Launcher/LauncherProvider.qml` that
draws nothing and answers two questions: `results(query)` returns plain
snapshot rows (title, subtitle, an icon-theme name or a glyph, the hint beside
the selected row, a score), and `action(row)` returns what activating one
does as data — a Settings target, a detached command, or a function to run
once the launcher has closed — which the launcher carries out. A view is an
ordered list of providers, and that order is the ranking between sources: a
provider's rows always sort ahead of the next one's, and the score only
orders rows within a provider. The applications view is applications, named
workspaces, open windows, Settings rows, then system actions; the clipboard view is the
clipboard alone. `Launcher/Match.js` is the one text matcher. To add a
source, write a provider and add it to a view; never branch on a row's kind
in the delegate, and keep rows free of live objects that can be invalidated
while the list is open.

With a query, the applications view lists matching open windows after the
applications, then Settings rows, then system actions: Lock, Suspend,
Restart, Shut down, the session exit with the power panel's truthful label,
Toggle dark mode, and Toggle Do Not Disturb. An empty query shows
applications only. Restart, Shut down, and session exit need a second Enter
on an armed row, which disarms when the selection, query, view, or open
state changes. The commands come from `Services/PowerActions.js` and the
existing theme and notification paths, never a second implementation. That
is the whole of the launcher's scope beyond applications and clipboard.

`WindowsProvider` reads `hyprctl -j clients` once per open, keeps primitive
rows (`Launcher/Windows.js` parses and validates them), and drops them when
the launcher closes, so a row never outlives the open it was read for. A
window matches on its title, its application's name, and its class; equal
matches order by recent use. Activating a row focuses that window where it
is, with `hl.dsp.focus({ window = "address:…" })` through
`Hyprland.dispatch`, after the launcher has closed; it never moves a window
or summons a workspace. The address is checked against a strict pattern
before it is written into the dispatcher expression.

Rows select on pointer movement, never on hover alone: a list that scrolls,
re-ranks, or opens under a resting pointer must not change what Enter
launches. The empty-query order comes from use, not a fixed list:
`Services/LauncherUsage.qml`, one instance on `ShellRoot`, is the sole
writer of `~/.local/state/blankweave/launcher-usage.json` (desktop-entry
ids, counts, and last-launch times only; atomic, bounded, tolerant of a
missing or corrupt file) and ranks by `log2(1 + count) * 2^(-ageDays / 30)`
against a shell-start reference time, so consecutive opens never reshuffle.
With no history it falls back to installed categories (terminal, browser,
files, Settings), then name. It records nothing else.

Because the surface is per-screen, the open state and the active view live on
`ShellRoot`, not on the launcher: `toggleLauncher(mode)` switches views when
the requested one is not already showing and only closes when it is, so the
clipboard key never dismisses an open application list. A clipboard row is
copied by passing its cliphist id as an argument to `sh -c`, never by splicing
it into the command string, because a preview is arbitrary clipboard content.

### Theme system

A theme is a directory holding `theme.json` with two modes, `dark` and
`light`. `Super+T` flips the mode of the active theme and never changes the
theme itself. Bundled themes live in `defaults/themes/<id>/` (mirrored to
`~/.local/share/blankweave/themes/`), and a user theme in
`~/.config/blankweave/themes/<id>/` shadows a bundled one with the same id. The
default is `obsidian`: Obsidian in dark mode, Porcelain in light; `moss` is
the bundled green counterpart (Moss and Sage), and `aurora` pairs Aurora Night
with Aurora Day.

Each mode carries:

- `colors`: the shell palette, exactly the tokens `Theme.qml` exposes
  (`canvas`, `barSurface`, `barHighlight`, `panelSurface`, `surface`,
  `surfaceRaised`, `surfaceHover`, `surfacePressed`, `scrim`, `text`,
  `textMuted`, `accent`, `accentBright`, `accentSurface`, `outline`,
  `outlineStrong`, `divider`, `success`, `warning`, `critical`). All are
  required, as CSS `#rrggbb` or `#rrggbbaa`. The neutrals are tinted towards
  the accent, so a theme is a whole palette, not one accent colour.
- `lock`: the Hyprlock treatment. It sits on the wallpaper, so it carries its
  own text, accent, and surface values plus the `contrast`, `brightness`, and
  `vibrancy` applied to the wallpaper.
- `wallpaper` (relative to the theme directory), `ghostty` (a Ghostty theme
  name), `iconTheme`, `cursorTheme` (an installed XCursor/Hyprcursor theme;
  the bundled themes pair Bibata Modern Ice with dark and Modern Classic with
  light), and `label` (the mode's display name).

An optional `design` block can appear at the theme root and in each mode.
`theme-apply.sh` validates and merges `defaults/themes/design-defaults.json`,
the root overrides, then the active mode's overrides. Only the defaults' known
tokens are accepted: `spacing`, `shape` (shell, window, notification, and
lock-field radii and border widths), `typography` (families, sizes, weights),
`sizes` (bar, widget, and icon dimensions), `motion` (duration and easing), and
`materials` (gradient enablement, colours, and direction). Aurora uses root
shape, spacing, motion, and gradient settings with per-mode gradient colours.

Two system treatments belong to the theme rather than a mode: `folderColor`,
a Papirus folder colour name applied to every installed Papirus variant, and
`plymouth`, the `logo` and `progressBar` PNGs (relative to the theme
directory) for the boot splash, which always uses the dark mode's canvas and
accent because the firmware and console around it are dark. Both need root,
so `theme-apply.sh` only stages them: it renders
`plymouth/blankweave/blankweave.script` from its template next to a copy of the
artwork under `~/.local/share/blankweave/`, and `status` reports
`system.pending` when the installed folder colour or splash differ from the
stage. `scripts/theme-system.sh` (root) installs them: `papirus-folders` per
Papirus variant, the staged splash into `/usr/share/plymouth/themes/blankweave`
with an initramfs rebuild only when a file changed, and the `vt.default_*`
console colours in the systemd-boot entries. The Plymouth message callback
renders status text only in `boot` and `resume` modes; shutdown/reboot/halt keep
the full splash clean. `scripts/configure-kernel-command-line.sh` reconciles
the quiet kernel, systemd, udev, and cursor tokens in every Linux systemd-boot
entry without replacing unrelated options or the active theme's console
colour. `install.sh` runs these on every
apply, `blankweave theme set` runs it through sudo, and `blankweave theme sync`
runs it alone for a switch made from the bar, which cannot prompt.

`scripts/configure-plymouth-transition.sh` restores the package-provided
`plymouth-quit{,-wait}.service` units if a former display-manager
handoff masked them, then overrides only the quit command with Plymouth's
`deactivate` followed by `quit --retain-splash`. Getty waits on the existing
quit synchronization point, so Hyprland replaces the retained framebuffer
without a text-mode frame. Once Hyprland owns DRM,
`clear-boot-console.sh` clears tty1's hidden text and scrollback buffers; when
the compositor releases DRM during shutdown, the theme-coloured blank VT is
shown until the package-provided shutdown Plymouth service takes over. Do not
add sleeps, a custom shutdown service, or shortened global stop timeouts.

`defaults/shell/theme-apply.sh` is the only writer of
`~/.config/blankweave/theme.json` — the persisted `{theme, mode}` selection
together with the resolved values of the active mode — and of every config
rendered from a `.tmpl`:
`ghostty/config`, `hypr/hyprlock-theme.conf`, and the optional
`voxtype/config.toml` next to their templates under
`~/.local/share/blankweave/`, plus `~/.config/blankweave/theme.lua`, which
`hyprland.lua` loads through `pcall` for the window border colours and the
cursor theme with a built-in fallback. Templates use `{{path}}` placeholders
resolved against the resolved theme (`{{colors.accent}}`, `{{lock.contrast}}`,
`{{modes.light.ghostty}}`, `{{modes.dark.colors.canvas:plymouth}}`; the
resolved state carries both modes' palettes for that). Substitution is
single-pass, an unknown placeholder or a missing token aborts the render
before any output is touched, and outputs are staged and renamed so a reader
never sees a half-written file. The script then sets the portal colour
scheme, icon theme, and cursor theme through `gsettings`, writes the GTK 3/4
`settings.ini` with the same three, sets the mode's wallpaper, touches the
config symlinks for inotify readers, runs `hyprctl
reload`, and switches the running compositor's cursor with `hyprctl
setcursor` (`env()` in the config only seeds a new session; running GTK apps
keep their cursor until relaunched). Those side effects are guarded by `command -v`,
`WAYLAND_DISPLAY`, and `HYPRLAND_INSTANCE_SIGNATURE`, so the same script runs
from `install.sh` (as the user, after ownership is fixed) with no session.
The GTK theme name is pinned to `Adwaita` in both modes; the mode reaches
GTK 3 through `gtk-application-prefer-dark-theme` in `settings.ini` and
everything else through the portal colour scheme (see the Electron gotcha).

`Theme.qml` reads `~/.config/blankweave/theme.json` through a watched
`FileView`, converts CSS `#rrggbbaa` to Qt's `#aarrggbb`, and exposes `dark`,
`mode`, and `themeId` alongside the colour tokens; until the first apply it
falls back to the bundled default's dark mode, and a mid-write read keeps the
last good palette. The state file is rewritten in place with a single write
rather than renamed, because Quickshell watches that path. `wallpaper.sh
theme` reads the same file at startup. `Super+Shift+W` cycles that wallpaper
together with extras in `~/.config/blankweave/wallpapers`, which the installer
never deploys or wipes; an empty extras folder is a no-op back onto the theme.
Ghostty is not re-rendered per mode:
its template emits `theme = light:…,dark:…` from both modes and Ghostty
follows the portal colour scheme. A theme switch changes that pair, and a
surface that is already open keeps the pair it resolved at creation even
after Ghostty's own file-watch reload, so the script activates Ghostty's
`reload-config` D-Bus action — guarded by `NameHasOwner`, because the name is
activatable and a bare call would launch a terminal. GTK3 apps (Thunar) still
only pick a change up on restart.

A theme is validated by value before anything is written
(`shell/theme-validation.py`): colours must be six- or eight-digit hex, lock
numbers finite and in range, and wallpaper and artwork paths relative and
inside the theme directory. `folderColor` and `plymouth` are optional: a
personal theme without them leaves the folder colour and the installed
splash alone. A wallpaper file that does not exist, an unknown key, and an
icon or cursor theme that is not installed are warnings, not failures. The apply is two-phase: every template,
artwork copy, and toolkit output is rendered into staging, the rename loop
is the commit point, `theme.json` is written in place last, and only then do
the desktop side effects run, so a bad theme leaves the previous one fully
in effect. `blankweave theme lint [id]` runs the same validation plus the
shared `theme_contrast.py` assertions over bundled and personal themes,
read-only. `list` marks an invalid theme with its reason, and both theme
menus show it disabled.

`blankweave theme list|status|set <id>|mode dark|light|toggle|sync` is the
public entry point and delegates to the deployed script, adding the sudo
step after `set`. The display panel hosts the same choice: its theme row is
built from `theme-apply.sh list` (whose entries carry each mode's accent for
the swatch), runs `theme-apply.sh set <id>`, and shows a hint while `status`
reports `system.pending`. Shell fonts, geometry, and motion come from `design`
tokens through `Theme.qml`; palette alpha controls surface translucency and
`design.materials` controls optional gradients. User text scale, cursor size,
and accessibility preferences stay outside the theme (`interface.json` and
`accessibility.json`); high contrast and reduced motion take precedence over
theme values. Compositor gaps, opacity, and animations remain in the
Hyprland configs, not in `design`.

Shape reaches every surface through tokens, so a theme's corners are one
decision. `panelRadius`, `controlRadius`, and `borderWidth` drive the shell,
and the Hyprlock panel and its borders; `windowRadius` and
`windowBorderWidth` drive Hyprland windows, `notificationRadius` the
notification cards, and `lockFieldRadius` the Hyprlock input. Their defaults are the
values Obsidian and Moss have always rendered (windows 10 and 2), except
that panels (20), notifications (20), and controls (10) were rounded and the
lock field (27, half its height) became a pill, to sit with the glass bar's
pill islands;
`tests/theme_render_checks.py` asserts those values; Aurora sets its own. The rendered `theme.lua` also
carries a per-mode window shadow (a low-alpha canvas tint in dark mode, a
much lighter neutral in light mode), because Hyprland's default shadow draws
a black keyline around every light-mode window; `hyprland.lua` keeps its
`pcall` and per-field fallbacks.

Colour roles the shell relies on: secondary text is `textMuted` with no
extra opacity (stacking opacity on it fell below 2:1 in light mode); accent
text and text selection use `accentBright`; `divider` is only a decorative
grouping line and never a foreground; slider tracks, bar separators, and
small inactive marks use `outlineStrong`; a gauge ring's track is the quieter
`outline`, because its fill alone carries the reading and must not blend into
it; an animated state fill fades out to `stateFillClear` (the hover colour,
fully clear), never `"transparent"`, which is transparent black and drags the
fade through grey, and `tests/quickshell-style.sh` rejects the latter; a slider's filled range and handle
stay `accent`. `tests/theme-apply.sh` runs `tests/theme_contrast.py` over
every bundled theme and mode with alpha compositing: text, secondary,
status, lock, notification, and accent text need 4.5:1; slider track and
fill against their surface, bar separators, and active bar marks need 3:1;
decorative dividers 1.5:1. A new or retuned theme has to pass it.

### Web apps

A web app is a site run in Helium's `--app=<url>` mode, the way Omarchy does
it with Chromium: a window with no browser chrome that joins the running
Helium instance (so it shares the browser's logins) and carries the class
`chrome-<host>__<path>-Default`, the path's slashes turned into underscores.
`defaults/shell/webapp.sh` is the single owner of the entries: `install`,
`remove`, and `list` manage `~/.local/share/applications/blankweave-webapp-<slug>.desktop`
with the icon installed into the user's hicolor theme under the same name and
`StartupWMClass` set to that class, and `sync` converges the entries tagged
`X-Blankweave-Webapp=bundled` on `defaults/webapps/webapps.tsv` (tab-separated
name, URL, icon URL) while leaving user-installed entries alone. `install.sh`
runs `sync` as the user after the theme apply; it is a no-op without
`helium-browser`, because Helium ships in the optional `desktop` profile, and a
failed icon download degrades to the theme's `web-browser` icon rather than
failing the apply. The URL goes into a desktop `Exec` line, so the script
refuses anything that would need Exec quoting instead of escaping it. Gecko
browsers (Firefox, Zen) have no equivalent of `--app`, which is why this is
tied to Helium. `blankweave webapp` is the public entry point.

### Hardware detection

`scripts/hardware-capabilities.sh` is the single detector used by setup,
installer, update preflight, and doctor. It emits stable additive identifiers
for Intel/AMD/NVIDIA GPUs, Intel audio firmware, battery, internal display and
backlight, DDC display, Bluetooth, and gaming support. The installer persists
the result as `~/.local/share/blankweave/hardware-capabilities.json`.

GPU monitoring remains runtime-adaptive: NVIDIA uses `nvidia-smi`, AMD uses
amdgpu sysfs telemetry, and Intel uses `intel_gpu_top` with `CAP_PERFMON`.
The installer applies that capability and installs a pacman hook to restore it
after `intel-gpu-tools` upgrades. If live Intel telemetry is inaccessible, the
widget keeps the GPU visible with its sysfs clock data and marks utilization
unavailable; it must never derive utilization from the requested clock ratio.

## Common tasks

### Adding a new app config

1. Create `defaults/<app>/` with config files
   (a file that carries colours is a `<name>.tmpl` registered with
   `theme-apply.sh`; see "Adding a themed config")
2. In `install.sh`: add `cp -rv` line in "COPYING DEFAULTS" section
3. In `install.sh`: use `user_config_link` in "SYMLINKING CONFIGS"; never remove user configs

### Adding a hardware capability

1. Add its detection and a fixture to `scripts/hardware-capabilities.sh` and
   `tests/hardware-capabilities.sh`.
2. Put additive packages under `packages/capabilities/<capability>/`.
3. Branch on the capability only where configuration cannot adapt at runtime;
   never introduce a machine name or combined laptop/desktop profile.

### Extending Settings

The native Settings window lives in `defaults/quickshell/Settings/` and is
instantiated once in `shell.qml`. Open it through `blankweave settings`, the
`settings` shell IPC method, or the system overview action. `Catalog.js` owns
category and setting IDs, descriptions, search aliases, and control kinds; it
must never execute commands or write configuration. `SettingsContent.qml` is the view,
and `Services/SettingsAppearance.qml` adapts the existing theme helper and the
single shared `ShellPreferences` instance. Do not introduce another writer for
`shell.json` or theme selection. Only controls backed by implemented services
may be enabled; an unavailable control stays disabled and never implies
observed hardware state. Escape is layered and there is no window-level
`Shortcut` for it, because a shortcut would take the key before a field's own
handler: a popup or inline editor closes first, a text field clears and then
releases focus, the search field clears and then closes the window, and only
an unfocused view closes directly. Search normalises case, hyphens, and
spacing, requires every query word, prefers word-start matches, and ranks
title above alias above description; every catalog row carries the aliases
people type ("wifi", "trackpad", "dnd"), so add them with any new row and
cover the query in `tst_settings.qml`. Pages carry no status banner; guidance
the user must act on sits as helper text beside its control. Add later page backends independently, and extend the
row control types when their functionality becomes available. Settings tests
run through `tests/settings.sh`, using offscreen Qt tests and isolated Quickshell
processes so validation cannot modify the developer's desktop.

Settings is addressable. `openSettings(target)` takes a page id, an
unambiguous row id, or a qualified `page/row`; a page id wins a collision
(`input` is the page, `sound/input` the microphone row), an unknown target
opens the default page, and a row link reuses search-result scrolling and
highlighting. Quickshell IPC needs exact argument counts, so `settings()`
stays for existing callers beside `settingsTarget(target)`, and
`blankweave settings [<id>|--list]` dispatches between them; `--list`
parses the deployed `Catalog.js` read-only. Every bar panel with a Settings
counterpart ends in one footer action from `Components/PanelSettings.js`
(the single panel → Catalog table, checked against the Catalog by a test);
a gear always means Settings and the audio mixer keeps a mixer glyph.
`Super+/` opens the Keyboard shortcuts row.

Settings has one control per job. A binary setting is a `SettingsSwitchRow`:
activating it shows the requested position as pending, refuses a second
activation, and settles only on the backend's readback, returning to the
actual state with an error underneath when the write fails. Anything with
more than two states stays a menu. A destructive or disruptive action is a
`SettingsConfirmButton` on the power panel's model: the first activation
arms it in place with a label that says exactly what will happen, the second
performs it, and it disarms on timeout, focus loss, Escape, a changed
target, or the page or window closing. Actions that need typed input keep
their inline form, whose labelled submit is the confirmation, and the
display mode preview keeps its 20-second keep-or-revert watchdog. Helper
failures are structured (`message`, `detail`, optional `field`): the main
line is a plain sentence in `critical`, the raw text sits behind "Show
details" with home paths and secrets redacted, validation names the field's
label rather than its key, a cancelled authorization is a quiet
"Cancelled", advisories stay `warning`, and progress text is muted.

Settings says where each setting lives. A Catalog row (or its page) carries
`file`, the path of the file that stores it, or `store` for a system store
such as NetworkManager profiles or the desktop settings database, with
`relatedFiles` for generated companions; take the value from the code that
writes it, and `tests/settings_files_test.py` checks every path against the
writers and against the README's Files list. The row shows "Stored in …"
with Copy path and Open folder, names a personal override that takes
precedence when one exists, and is findable by file name. A refusal names
the file it is about through `file_refusal` in on-screen messages only;
durable job records use `error_result(..., shareable=True)` and doctor
reports keep their redaction.

`~/.config/blankweave` holds configuration only. Locks and transient
scratch go through `shell/runtime_paths.py` (`runtime-paths.sh` for bash):
`$XDG_RUNTIME_DIR/blankweave/`, mode 0700. A caller that lost the variable
but runs with the account's real home, which is how the installer runs
helpers through sudo, resolves the same `/run/user/<uid>` so it shares locks
with the live session; only a caller with no session at all falls back to
`~/.local/state/blankweave/locks/`. Every holder of a lock must use the
helper, never a literal path, or two writers stop excluding each other.
Preferences, ledgers, revisions, jobs, and recovery snapshots are durable
and stay where they are; atomic-replace staging stays beside its target.

`Services/SettingsCapabilities.qml` reads `hardware-capabilities.json` once.
A Catalog row with `requires` (battery, `display-brightness`, bluetooth,
`wifi`) is left out of its page, search, and row deep links when the
capability is absent, a link to a hidden row opens its page, and a missing
or malformed file shows everything. That is the only reason a row is ever
hidden. `SettingsComboBox` gains a type-to-filter field at twelve or more
options (typing filters, Up/Down move, Enter selects, Escape clears the
filter and then closes) and is unchanged for short menus. Date and time are
separate controls that follow the shell's time format and are disabled
while network time is on. Each removable drive has Mount, Unmount, and
Eject through user-scoped UDisks with identity rechecked before the action
and state read back after it; a whole disk is read-only if any part of it
backs `/`, `/boot`, `/home`, the EFI partition, or swap, and serial numbers
are never shown. Updates has one detached, cancellable check that shows the
installed and newest release with the `RELEASES.md` sections in between
(annotated-tag messages as fallback), and applying opens Ghostty on
`blankweave update`, because it needs sudo and a confirmed plan.
Notifications is its own page with its row ids unchanged, and the
Accessibility text-size row links to the canonical one on Appearance.

`SettingsOperationsService` owns the remaining system providers for the window;
`SettingsOperations` is a pure view so standalone Qt tests can inject a backend.
`operations-settings.py` dispatches only registered domains and actions, validates
captured revisions, passes requests through stdin, and records detached jobs in
private XDG state. Never persist credentials in job records or arguments. Only
safe read operations advertise cancellation. Package/account/storage privilege
uses the isolated, root-owned `/usr/lib/blankweave/settings-system` helper and
its administrator polkit action; it must never import user-writable modules.
Keep its JSON operations strictly allowlisted. Backend tests mock all host
mutations; the restic round-trip test uses only a temporary local repository.
A field that sets a new secret which cannot be read back (account, sharing,
and backup-repository passwords) declares `confirm=True`; fields that enter an
existing secret to authenticate do not. The confirmation value stays in the
view: Settings disables submit until both match, and the dispatcher rejects a
mismatched `<key>_confirm` companion and strips it before any worker runs.
`pacman-contrib` is required and the apply enables the packaged
`paccache.timer` (three versions kept per package); doctor warns when it is
off. Storage offers two confirmed cleanups: the allowlisted
`package-cache-clean` system operation, which takes only `{}` and runs
`paccache -rk3` then `paccache -ruk1`, and a user-scoped Paru cleanup that
removes only `~/.cache/paru/clone`, refuses a symlinked or foreign-owned
path, and never touches the network. Never empty the pacman cache: rollback
and offline repair install from it. Cache sizes are read only while Storage
is visible, within a time and entry bound, and say so when the bound is hit.
Hibernation boot preparation is limited to the layouts documented in README;
never expand that support without rollback tests and real resume validation.

`Services/SettingsDisplays.qml` reads connected monitors through
`monitor-layout.sh status` while the Displays page is visible and refreshes
after every scale, position, or mode command. That helper remains the sole monitor-config writer.
Selection follows connector identity across refreshed lists; the helper persists
choices by display description. Numeric scale controls show the compositor's
effective scale, with a separate notice when a saved preference differs. Empty,
unreachable, and malformed status disable writes. Keep backend tests isolated
from the real compositor using `tests/fixtures/settings-displays.sh`.
Position controls require an external display and at least two connected
monitors. The menu represents saved relative placement, not inferred live
geometry; show current coordinates separately. Revalidate queued commands
after discovery completes, so a disconnected target or lone display is not
positioned. `SettingsRow` supports optional backend `canApply(id)` and
`description(id)` methods for per-control availability and explanations.

Resolution and refresh choices come from each monitor's reported modes. A mode
preview changes only live state; `mode-confirm` saves it by description, while
`mode-revert` restores the previous mode, scale, and coordinates. A detached
20-second watchdog performs rollback even if Settings exits. The helper locks
all monitor mutations while a preview is pending; token checks keep delayed
watchdogs from affecting newer previews. Mode fields must survive subsequent
scale and position changes. The confirmation controls stay visible by scrolling
to the top of the page; leaving Displays requests an early revert. Test this
lifecycle with `tests/monitor-modes.sh` against a fake compositor.

`monitor-setups.py` is the monitor helper’s internal layout module; invoke it
through `monitor-layout.sh`, which owns the shared writer lock and watchdog.
It normalizes compositor mirror IDs to connectors using `monitors all`, renders
validated Lua rules, and stores named snapshots in `monitor-setups.json`.
Snapshots include active modes, numeric scales, coordinates, rotation, and
mirror sources by display description. Restoring requires the same connected
displays and supported modes. Missing hardware is explained in the saved-setup
list. Mirroring and setup restore share the mode preview token/countdown and
confirm/revert commands, but restore the whole previous layout on cancellation.
Read back geometry and mirror relationships before confirmation. Mirroring
only persists the selected output; a setup restore persists the entire snapshot.
Mirrored outputs remain selectable for brightness and extending, while their
independent mode/scale/position controls are disabled. Never permit mirror chains
or a source to mirror one of its own outputs. `tests/monitor-setups.sh` exercises
these paths with an isolated, stateful compositor fixture.

`SettingsNightLight` owns a hyprsunset process for the lifetime of the shell,
including while Settings is hidden. `night-light.py` validates and atomically
saves `night-light.json`, generates native schedule profiles, and refuses to
replace a foreign daemon. Only read-only IPC queries belong in status; bare
`hyprctl hyprsunset identity` is a mutation. Restart on preference changes and
allow explicit retry after failure. `tests/night-light.sh` checks ownership and
Off → On → Off → On lifecycle against an isolated daemon fixture.

ICC imports go through `monitor-layout.sh profile-import/profile-set/profile-delete`
and its existing lock. `display_color.py` validates RGB display profiles using
Little CMS and copies them into a content-addressed user library. Assignments
are per display description and use SDR sRGB output. Hyprland does not expose
the active ICC path, so show saved assignments, never verified active profiles.
Clearing an ICC assignment reloads compositor configuration because Hyprland
rejects empty ICC paths; reapply the live layout afterward. Preserve assignments
through layout previews, rollback, and setup restore;
saved setups capture geometry, not color assignments. Prevent removal while
assigned, including to a disconnected display. `tests/display-color.sh` checks
validation, failure handling, import/removal, and layout preservation.

Settings reuses `DisplayBrightness` for the selected monitor, active only on the
visible Displays page. Its captured connector/generation isolates slow reads
and writes from later selections. It coalesces slider requests, cancels queued
work when hidden or disconnected, and reads back after writes before accepting
the level as confirmed. The same failure recovery applies to bar controls.
Only the selected monitor gets additional polling (10 seconds); do not attach
brightness reads to the layout service's faster poll. Test helper failures,
readback mismatches, and display-switch races with the isolated brightness
fixture. Slider rows use `value`, `adjust`, `apply`, and `hold` backend methods.

System appearance is an explicit Settings action. It uses `pkexec` with the
root-owned `/usr/lib/blankweave/theme-system` installed by `install.sh`, never a
user-writable script. Its polkit action requires administrator authentication
for an active local session. `--progress` emits stable stage markers; Settings
distinguishes cancellation, failure, and verification, and only confirms success
after refreshing theme status. A failed boot-image rebuild leaves `.sync-pending`
in the installed Plymouth directory so status remains pending and retries really
rebuild the boot image. Keep that marker until a successful rebuild.

`SettingsSystemSounds` reads desktop sound preferences only while Sound is open.
`system-sounds.py` uses the desktop GSettings store as the source of truth,
revalidates installed themes and writable keys before changing them, reads back
writes, and reports preview failures. Status is read-only. `gtk_settings.py`
merges GTK 3/4 fallback settings atomically under a shared lock; both appearance
and sound updates use it so they preserve each other's keys and user settings.
Do not imply these preferences control notifications or VoxType cues.
Tests mock GSettings and playback and isolate the native Settings backend.

`PowerService` shares power-profile state and writes between Settings and every
battery panel. Read saved automation once at startup; poll manual profile status
only while a view requests it. `power-profiles.py` reads the
running daemon without activation, supports the current and legacy D-Bus names,
and offers only reported profiles. Capture its unique owner when opening a
selection menu, recheck before writing, and verify the resulting active profile.
Never claim a requested profile is active before readback. Show unavailable
services, failed writes, performance degradation, and application profile holds;
manual profile changes release holds according to the daemon's own policy.
All mutation tests use an injected helper or fake bus; never switch the host's
power profile during validation. This control does not change idle or lock policy.

`PowerService` also owns the low-battery warning (`LowBatteryWatcher`), fed by
the native UPower aggregate battery and independent of bar visibility and
automatic profiles. Fixed 20%, 10%, and 5% thresholds fire once per discharge;
a charging or full state, or a five-point recovery, re-arms them. Empty and
pending-discharge states count as on battery; unknown, invalid, absent, or
non-system-battery data never triggers a warning or implies AC. Startup below a
threshold and jumps across several show only the most severe. The warning is a
per-screen overlay toast on the focused monitor (`LowBatteryToast`), drawn by
the shell so fullscreen and Do Not Disturb cannot hide it, never a notification
and never taking keyboard focus. 20% and 10% expire after eight seconds; 5%
stays until dismissed, charging, or its Suspend action, which shares
`PowerActions.js` with the power panel. Tests inject the battery device and
power actions and never read the host battery.

`power_policy.py` owns opt-in automatic profiles in `power-profiles.json`, with
atomic writes and a shared lock for preference changes, manual choices, and ticks.
The shell runs ticks every ten seconds while enabled, including with Settings
hidden; open profile menus pause polling and ticks only while Power Settings is
visible and not minimized. UPower's aggregate battery state and `OnBattery`
determine plugged-in, battery, and low-battery states. Empty/discharging states
remain on battery policy even when `OnBattery` is false; inferring AC requires
a charging, fully charged, or pending-charge state. Unknown
or absent battery data must never be treated as AC. A five-point recovery margin
prevents threshold oscillation. Persist successful transition identities across
shell reloads, including the boot ID and daemon owners; do not continually force a profile
when another tool changes it. Application holds defer pending transitions.
Revalidate the source and holds immediately before applying an automatic profile.
Manual choices from Settings or the bar durably disable automation before
writing (including an unchanged profile or failed write). Disabling alone leaves
the active profile in place. Saved preferences use compare-and-swap to reject stale
edits; corrupt files remain untouched. All tests use fake system buses, isolated
config/state directories, or the injected Settings helper.

`SettingsBattery` reads individual present system batteries through UPower only
while the Power page is visible and not minimized. `battery-health.py` excludes
peripheral, UPS, and aggregate devices; unknown health, energy, cycles, and
thresholds remain unknown. Charge-limit actions capture the daemon owner,
object path, and a hash of hardware identity, revalidate before calling
`EnableChargeThreshold`, and read back the resulting enabled state. Never expose
serial numbers or silently retarget a removed/replaced battery. UPower owns the
configured thresholds and their persistence: support its on/off control without
writing sysfs or inventing a percentage for firmware-managed charging. All
mutation tests use fake buses/helpers; never change host charging limits in tests.

`SettingsIdle` exposes separate AC/battery dim, lock, screen-off, and suspend delays through
`idle-policy.py`. Preferences are strict, atomic, compare-and-swap JSON in
`idle.json`. The Hyprland autostart wrapper supervises only its own Hypridle
child, persists across Settings closing, and switches generated runtime configs
on power-source changes. Without a saved `idle.json` the defaults differ by
power source: on mains the screen dims at 300 seconds and locks at 600 with
no automatic suspend, on battery it keeps 150/300/360/1800 seconds, and a
machine with no battery uses the mains policy. A saved policy is never
migrated. Managed configs also turn the displays off after about 45 seconds
of no input while the session is locked, including after a manual lock,
through a conditional listener in the same Hypridle child.
Never overwrite custom Hypridle entry files or foreign symlinks; those make the
Settings controls unavailable. Preserve manual locking and lock-before-sleep. Each idle action can be Never;
short screen-off/suspend delays move enabled locking/dimming earlier.
Settings must distinguish saved/pending state from acknowledged application.
Tests use fake Hypridle/hyprctl processes and isolated XDG paths, never host idle,
lock, screen-off, or suspend actions.

`SettingsPointer` uses `pointer-settings.py` for live global options and saved
per-device overrides. The helper owns `pointer.json` and its generated
`pointer.lua`; `hypr/input.lua` loads it before personal overrides and publishes
an acknowledgement revision. Never infer effective per-device values from global
options: label them as saved overrides. Classify touchpads using udev properties,
not name substrings. Capture the compositor session, config revision, device name,
and address before writes; reject stale/replaced or ambiguous devices. Changes
reload configuration, verify global readback and the loaded revision, and roll
back files/live state on failure. Keep tests on mocked IPC or fixture helpers;
never mutate host input settings from automated tests.

### Adding a new Quickshell module

1. Create `defaults/quickshell/Modules/<Name>Widget.qml`
2. Build on `Components/WidgetFrame.qml` for standard bar behavior; set `icon`
   for a Nerd Font glyph or `iconMark` for a vector mark from `Assets/marks.js`
3. Use a native Quickshell service where available; otherwise use `ScriptPoller`
4. Add the module to the appropriate island in `Bar/Bar.qml`
5. Keep colors and geometry in `Theme.qml` instead of defining them per module
6. Persist any user-facing choice the widget offers through
   `Services/ShellPreferences.qml` rather than a plain widget property

### Adding a new shell script

1. Create in `defaults/shell/<name>.sh` with `#!/usr/bin/env bash`
2. It will be auto-deployed and made executable by `install.sh`
3. Reference in configs as `~/.local/share/blankweave/shell/<name>.sh`

### Adding a migration

1. Add an executable `migrations/YYYYMMDD-description.sh`.
2. Keep it user-scoped, non-privileged, host-independent, and idempotent.
3. Leave packages and declarative configuration in `install.sh`; migrations are
   only for one-time state transitions that cannot be expressed by redeployment.

### Adding a theme

1. Copy `defaults/themes/obsidian/` to `defaults/themes/<id>/`, or to
   `~/.config/blankweave/themes/<id>/` for a personal theme, and edit
   `theme.json`. Both modes and every palette token are required; wallpaper
   paths are relative to the theme directory. Optionally add root and/or
   per-mode `design` overrides using the tokens in
   `defaults/themes/design-defaults.json`; omitted tokens inherit defaults,
   and mode overrides win over root overrides.
2. Render the wallpapers with `scripts/render-wallpaper.py <theme.json>
   <dark|light> <output>` (runs under `uv`, needs no install). The
   composition is fixed — a tilted field with a luminous ribbon and fine
   grain — and only the colours come from the palette, so a rendered
   wallpaper is always in keeping with its theme; Obsidian keeps its
   original renders. Tune the palette, not the script, when the result is
   off, and view both modes: a light mode needs far stronger weights than
   a dark one because its accent is mixed into a near-white field.
3. Retune `lock` for the new wallpapers instead of copying the palette into
   it; the lock screen needs more contrast than the bar.
4. Render the boot splash artwork with `scripts/render-plymouth.py
   <theme.json> defaults/themes/<id>/plymouth`. It tints the master drawing
   in `defaults/plymouth/artwork/` — drawn in two hues, 220° for the mark
   and 270° for the ribbon and wordmark — between the dark mode's `accent`
   and `accentBright`, so change the artwork there, never per theme. Pick
   `folderColor` from `papirus-folders -l` and a `cursorTheme` that is
   installed by the package manifests.
5. Check both modes with `theme-apply.sh set <id>` and `theme-apply.sh mode
   light`; the renderer rejects a missing token before touching any output.
   `tests/theme-apply.sh` renders every bundled theme in both modes and
   `tests/theme-system.sh` exercises the root-side sync against a sandbox.

### Adding a bundled web app

1. Append a tab-separated `name`, `URL`, `icon URL` line to
   `defaults/webapps/webapps.tsv`; the icon must be a PNG or SVG (the
   `homarr-labs/dashboard-icons` CDN carries most services).
2. Verify the class Helium gives the window (`hyprctl clients -j`) matches
   the entry's `StartupWMClass` if the URL carries a path.
3. `tests/webapp.sh` lints the manifest and exercises the script against
   stand-ins for the browser and the download.

### Adding a themed config

1. Name the source `<file>.tmpl` and reference tokens as
   `{{colors.<token>}}`; never write a hex value into a template.
2. Add a `render_template <format> <template> <output>` line to `render_all`
   in `theme-apply.sh`, choosing the consumer's colour notation as the
   file-level format and overriding single placeholders with
   `{{token:format}}` where one file mixes notations.
3. Symlink the rendered output, never the template, from `~/.config/`, and
   cover the rendered lines in `tests/theme-apply.sh`.

## Gotchas

- Colour notation differs per consumer and is handled by the renderer's
  formats, never by hand: `css` (`#rrggbb[aa]`),
  `hypr` (`rgba(rrggbbaa)`, Hyprland and Hyprlock), `rgb` (opaque
  `#rrggbb`), `plymouth` (`r, g, b` as 0–1 floats for
  `Window.SetBackground*Color`). Hyprlock needs `##` before a Pango hex colour, so that template
  writes `#{{lock.placeholder:rgb}}`
- Quickshell colours and design tokens come from the resolved theme through
  `Theme.qml`; geometry, fonts, motion, and gradients inherit shared defaults
  with root and per-mode overrides, subject to user sizing and accessibility
- GTK3 apps (Thunar) don't react to live gsettings changes on Hyprland — only libadwaita apps do
- Never switch `gtk-theme` between `Adwaita` and `Adwaita-dark` to express the
  mode. Chromium, and so every Electron app, derives the colour scheme it
  gives the page from the window background of the GTK theme it has loaded
  and recomputes it on every `gtk-theme-name` change; `Adwaita-dark`
  evaluates light there and overrides the portal's `color-scheme`, so
  Obsidian and T3 Code followed the first `Super+T` after launch and ignored
  every later one. The name stays `Adwaita` and the portal's `SetDarkTheme`
  flips GTK's prefer-dark-theme itself. GTK 3 never restyled on the name
  flip anyway. Verify Electron behaviour by launching the app with
  `--remote-debugging-port` and reading `matchMedia('(prefers-color-scheme:
  dark)')` over CDP while toggling; unset `ELECTRON_RUN_AS_NODE` first when
  running from inside an Electron-hosted shell
- Commands registered by `autostart.lua` run in parallel; chain with `&&` for ordering
- `awww img` only paints the outputs that exist when it runs, and the daemon's cache is keyed by connector name, so a monitor plugged in after startup stays black. `autostart.lua` subscribes to `monitor.added` (the callback receives the compositor's monitor object; its `.name` is the connector) and runs `wallpaper.sh restore <output>`, which repaints the current wallpaper without a transition once awww lists the output. Test hotplug paths with `hyprctl output create headless` / `hyprctl output remove HEADLESS-N`, and register hooks at runtime with `hyprctl eval` rather than reloading the config
- `force_default_wallpaper = 0` and `disable_hyprland_logo = true` in `hyprland.lua` — otherwise Hyprland flashes its own wallpaper on startup
- `focus_on_activate = true` in `hyprland.lua` — otherwise Hyprland drops xdg-activation requests, so clicking a link opens the tab in the already-running browser without ever moving you to its workspace. Hyprland exposes no per-window rule for this, so the setting is necessarily global and any app that requests activation can pull focus

`Services/SettingsKeyboard.qml` reads installed XKB layouts/variants and live
keyboard state through `keyboard-settings.py`. Input-page visibility controls
polling; writes refresh even after the page is hidden. The editor snapshots the
live config, saved revision, and compositor session, so stale drafts are rejected.
It supports one to four unique layout/variant pairs, reordering, reset, and XKB
group-switch shortcuts while preserving other options. Custom keymap files and
custom rule sets are read-only. `keyboard.json` and generated `keyboard.lua` live
under the Blankweave config directory; `hypr/input.lua` loads them before personal
overrides. Writes use atomic replacement, reload/readback, and rollback on failure.
Per-device layout switching checks name, address, layout list, and session before
switching; it does not persist device overrides. Input-method installation is out
of scope. Tests use `tests/fixtures/settings-keyboard.py`, never real input devices.

Keyboard Settings also owns repeat delay (100–2000 ms) and rate (1–100 per
second), a Caps Lock behaviour menu, and a compose-key menu, all through
`keyboard-settings.py` with the layout editor's guarantees. The XKB options
are validated against the installed rules and merged without disturbing
unrelated options or the group-switch option; compose on Caps Lock needs the
default Caps Lock behaviour, and choosing another clears it. Pointer
Settings offers "Secondary click" for touchpads through
`clickfinger_behavior`, globally and as a saved per-device override: off
keeps button areas, on makes a two-finger press the secondary click.

`Services/SettingsShortcuts.qml` exposes the bundled desktop actions through
`shortcuts-settings.py` and `shortcut-catalog.json`. Stable IDs in
`hypr/keybindings.lua` attach `blankweave:<id>` descriptions to live bindings;
the wrapper selects a saved key combination without replacing the dispatcher,
workspace callback, or repeat flags. Keep the catalog and Lua declarations in
sync: `tests/shortcuts_settings_test.py` executes the real Lua against harmless
stubs and checks every default. Personal and optional dictation bindings are
read-only. Custom commands and disabling actions are not part of this editor.

Shortcut preferences live in `shortcuts.json` and generated `shortcuts.lua` under
the Blankweave config directory. Saves snapshot the revision, session, live bind
list, and XKB options; validate known keys; check reported compositor conflicts;
then reload and verify the tagged binding, rolling back on failure. Personal
keycode bindings conservatively reserve their modifier combination because their
logical key depends on the layout. Application-local shortcuts cannot be checked.
Input-page visibility controls polling, and writes refresh even when hidden.
Native tests use `tests/fixtures/settings-shortcuts.py`, never real shortcuts.

`Services/SettingsInterface.qml` owns text/pointer size controls on Appearance
and Input & Accessibility through `interface-settings.py`. Text presets are
100%, 115%, and 130%; pointer presets are 24, 32, and 48 px. The helper owns
`interface.json` and generated `interface.lua`; `Theme.qml` only watches the JSON
and scales shared text tokens. Compatible applications receive the GSettings
text-scaling-factor; applications with independent font controls may not follow
it. Display scale and typeface are separate. Cursor updates reach Hyprland,
GSettings, and both GTK settings files through the existing locked GTK writer.

`hypr/env.lua` loads saved pointer-size environment defaults for future sessions.
`theme-apply.sh` reads the saved cursor size under the same `interface.lock`, so
switching themes cannot reset or race sizing changes. Theme application leaves
text scaling alone. Preference writes validate session/revision/desktop/theme,
verify reload and desktop readback, and roll back files and desktop values on
failure. Cursor UI reports the saved preference and desktop-setting drift;
Hyprland has no direct live cursor-size query. Tests use isolated compositor and
GSettings fixtures, and `settings-interface.qml` verifies live Theme font updates.

`Services/SettingsAccessibility.qml` controls reduced motion and high contrast
through `accessibility-settings.py`. The helper owns `accessibility.json` and
`accessibility.lua`, sharing `interface.lock` with sizing/theme changes and the
existing GTK writer lock. `hypr/animations.lua` loads saved animation preferences
after defaults, before personal overrides. Writes verify compositor animations
and GSettings, reject stale requests, and restore previous files/settings on failure.

`Theme.qml` watches accessibility preferences independently of the selected theme:
high contrast substitutes an opaque light/dark shell palette, and disabling it
restores the original palette. GSettings signals contrast to compatible apps;
legacy applications may not honor it. Reduced motion zeroes explicit shell
animation durations, disables compositor animations, writes the desktop/GTK
animation preference, and makes wallpaper changes immediate. Do not zero polling
or notification timers. New explicit UI animations must honor `theme.reducedMotion`.
Theme changes preserve accessibility preferences and GTK animation keys. Native
tests check both palettes' text/background contrast, restoration, and immediate
control transitions; helper and wallpaper tests never touch the host session.

`Services/SettingsDefaultApps.qml` and `default-apps.py` expose effective GIO
handlers for web/email links, folders, PDF, plain text, PNG/JPEG, MP3, MP4, and
ZIP. Choices intersect registered, visible desktop applications across every
listed MIME type; application launch shortcuts remain independently configured.
The helper atomically edits only selected `[Default Applications]` keys in
`$XDG_CONFIG_HOME/mimeapps.list`, retaining comments, unrelated associations,
fallback IDs, and file permissions. Reset removes selected user default keys.
Symlinked or malformed user files are not rewritten. A locked revision/context
check includes application identities and desktop-entry contents. Verification
uses a fresh GIO process; higher-priority overrides trigger rollback, preserving
external changes. Discovery and selection never launch applications. Native
controls freeze popup identities and revisions, refresh after hidden writes,
and only poll on the visible Apps page. Real GIO tests use disposable XDG trees.

The shell is the notification daemon; Dunst was retired on 2026-12-24.
`Services/NotificationService.qml`, one instance on `ShellRoot`, owns
Quickshell's `NotificationServer` and so the session's
`org.freedesktop.Notifications` name; never instantiate it a second time.
Its base type `Services/NotificationCenter.qml` holds everything else and
has no D-Bus or file access, so tests drive it with plain fake
notifications, and the rules themselves (timeouts, markup, the default
action, what Do Not Disturb holds) are the pure
`Services/NotificationPolicy.js`. Views get primitive snapshot rows keyed
`n<id>` (live), `h<n>` (archive), or `r<n>` (an archive row shown again),
and every action resolves the live notification by key. A sender's
replacement arrives as property changes on the existing object, not as a new
notification, and restarts its countdown. Quickshell reports
`expireTimeout` in milliseconds.

`Modules/NotificationToast.qml` draws up to four `NotificationCard`s, newest
first, at the top right of the focused monitor on the overlay layer
(`blankweave-notifications`), and never takes keyboard focus. Hyprland
dismisses a grabbed popup whenever an overlay surface unmaps, so an overlay
toast decides when to unmap through `Components/OverlayHold.qml`: it stays
mapped, drawing nothing and taking no input, while any bar panel is open and
unmaps only once the panel has closed. Every overlay toast uses it (the
notification stack, the OSD, the low-battery warning, the dictation
transcript, and the shortcut legend), and `tests/quickshell-style.sh` fails one that does not; a
toast with buttons also empties its input mask while held. Restoring a row
from the panel closes the panel, which would otherwise cover the card. Left and
middle click run the notification's default or sole action and then close
it; right click dismisses without acting; other actions are inline buttons.
Low urgency stays four seconds, normal six, critical until dismissed, and a
sender's own positive timeout wins. A hovered card does not count down, and
`IdleMonitor` holds non-transient cards once the user has been away for 120
seconds. An expired popup is closed towards its sender and kept in the
archive, a snapshot list of the last 100 that the bar panel shows and can
restore, remove, or clear; an archive row carries no actions, and transient
notifications are never archived. Body markup is not advertised: known tags
are stripped and entities decoded, never rendered. Quickshell hands a named
icon or a path back wrapped as `image://icon/…`; rows carry the bare value,
and `iconSource(row)` on the service is the one resolver for the card and
the panel: the sender's image or file, then its named icon, then the
sending application's desktop-entry icon, each lookup checked, and the bell
glyph when nothing resolves. The shell's Qt icon theme is not the desktop's,
so an unchecked name draws Quickshell's missing-icon checkerboard. Volume, brightness, the
battery warning, and dictation keep their own toasts and are not
notifications.

An activity is work in progress that a script or an agent posts with
`blankweave activity`; it is a card in the same stack, held by the same
centre, and not a notification. `shell/activity.py` turns a command line
into one JSON request on the `activity` IPC method and keeps no state; the
centre owns everything else and `Services/ActivityPolicy.js` holds the pure
rules (ids, bounded one-line text, progress, timeouts, result wording). A
running card never counts down. Dismissing it only hides it: the work stays
listed under Running in the bar panel, an update never brings the card back,
and the result does. A result is an ordinary card that leaves on time, waits
for an absent user, and is archived. Every activity ends by itself: on
`finish`, when the process named by `--pid` exits (one `tail --pid` per
owned activity in `NotificationService`, nothing polled), or after its
timeout without an update, which defaults to 15 minutes only when there is
no owner. An ending without a result says "Stopped without reporting a
result" and claims neither success nor failure. Under Do Not Disturb running
work stays off screen and is not counted as waiting; its result waits like a
notification. Activities live in memory, so a shell reload forgets the
running ones, and a `finish` that names its title still shows a result.
`blankweave activity run -- <command>` owns the activity with its own
process, passes the command's output and exit status through, and must run
the command unchanged when the shell is unreachable. `tests/activity.sh`
covers the command line against a stub, `tests/notifications.sh` the real
helper against the isolated shell.

`Super+BackSpace` dismisses the newest card through the
`notification(action)` IPC method; it is not `locked` and does nothing with
no card on screen. It is deliberately the only notification key: a key that
runs a card's action can land on a notification that arrived a moment
earlier, and the wider key layout belongs to a later change. A card's other
actions are `ControlAction`s with `outlined` set, because a button that
stands alone on a card needs an edge at rest; panel action rows stay
borderless.

Do Not Disturb and app muting have one writer, `notification-settings.py`,
shared by Settings, the bar, and the launcher. It owns `notifications.json`
(saved manual state, quiet hours, muted application names) and this login's
ledger, `notifications-state.json` in the runtime directory; the shell
follows both through `FileView` and writes neither. A watch cannot start on
a file that does not exist yet, so the service looks again every two seconds
until each file first appears, and a caller that has just run the helper
calls `reloadNotificationPolicy()`. Daily quiet hours use local time and may
cross midnight; the shell runs the helper's `tick` every 30 seconds even
while Settings is closed. The ledger tracks schedule-owned pauses: only
those are released at the end of a window, a manual change overrides the
current window, and the next window schedules normally again. Saved manual
Do Not Disturb is restored once per login. Until preferences exist,
reconciliation is inert. While paused, the shell holds everything except
critical urgency and shows the held notifications when it resumes; a
transient one is expired instead of replayed. A muted application, matched
by exact name, never reaches the screen, critical included, and is still
archived. Say "critical alerts still appear" wherever the interface
describes Do Not Disturb. The helper learns application names by asking the
running shell, read-only, through the `notificationApps` IPC method, and
reports none while the shell is down. Writes lock, reject stale revisions,
and restore both files after a failure. `SettingsTask` is the common JSON
helper adapter for subsequent Settings pages, with no optimistic updates.
The temporary Keep awake preview was removed; idle timeouts remain
authoritative.

Dunst ships a D-Bus activation file for the same name, so wherever its
package is still installed the bus would start it whenever the shell is not
holding the name. The `retire-dunst` migration removes only Blankweave's
exact Dunst links and its generated drop-in, and masks `dunst.service` for
the user only where the managed `dunstrc` link was in place; a personal
Dunst configuration is left alone and doctor warns that Dunst can still take
the name. The package is never removed. `tests/notifications.sh` runs the
real server on a private bus under an isolated home, and waits for it with
`NameHasOwner` because calling the name would activate an installed Dunst;
`tests/qml/tst_notifications.qml` covers the centre and the card. Never send
test notifications to, or stop the daemon of, the developer's session.

`startup-settings.py` manages existing XDG autostart desktop entries for the next
sign-in, never launches/stops processes, and leaves core Hyprland services alone.
System entries are disabled through user copies with Hidden=true; only copies
marked by Blankweave offer reset to the inherited system entry. Personal entries
keep their other keys, localized names, desktop restrictions, and commands.
Symlinked user entries and malformed files are read-only. Revisions include
source contents and the current desktop; settings follow XDG directory precedence.

`wallpaper-settings.py` owns `wallpapers.json`: per-display PNG/JPEG/WebP paths and
crop/fit/stretch/center modes. Unique monitor descriptions survive connector
changes; identical descriptions use connector-qualified keys. Writes reject stale
monitor snapshots, confirm awww image readback, and restore the previous image on
failure. Theme/cycle/hotplug painting re-applies custom overrides afterward;
reset follows the active theme. Missing custom files report errors without
silently deleting preferences. Lock-screen wallpaper still follows the shared
base theme/cycle source. Native image selection snapshots the target/revision.

Bar widget visibility and within-section ordering share the existing
`ShellPreferences` writer (`shell.json`). Normalization drops unknown/duplicate
IDs, appends newly introduced widgets, and keeps system/power menus available.
`WidgetSection` loads only enabled widgets and retains compact-window/battery
availability behavior; all displays use the same preferences. Settings exposes
left/center/right sections and reset without creating another file writer.

`webapps-settings.py` adapts the existing `webapp.sh` installer/remover without
launching the browser. Creation requires Helium, uses a browser icon (`-` in the
CLI), rejects colliding slugs/invalid URLs/multiline names, and escapes URL field
codes through the existing writer. Only user-created, nonsymlink entries can be
removed; bundled entries remain owned by manifest sync. Removal confirms the
selected identity/revision and retains browser session data.

`system-settings.py` reads selected hardware/software fields without identifiers
or serial numbers. Diagnostics run only after the explicit action, calling the
installed CLI with `doctor --normal --report` (no elevation). A private local
state file records timestamp, exit code, and plain-text output, including nonzero
findings. Timeouts keep the previous report. The native view displays and copies
reports on request; it does not trigger updates, repairs, or rollback.

The right bar keeps three groups: application indicators, device controls, and
system meters/power. Saved relative order is retained within each group; move
controls cannot cross group boundaries. Dividers follow visible groups rather
than specific widgets, avoiding orphan separators when widgets disappear.
