# quine-update

Quine Linux's System Update, and everything around it: the window, the
update bar's status (`update-check`), the post-update confirmation and
rollback, and the units and uupd drop-ins that tie them to uupd (Universal
Blue's updater). Packaged as one noarch RPM, `quine-update`, which
[quine-linux](https://forge.in.quineglobal.com/quine-global/quine-linux)'s
image installs.

The one piece not here is Kickoff's update bar, the start menu's banner that
reads `/run/quine-linux/update-status.json`: it's QML compiled into Kickoff,
so it lives in our
[plasma-desktop fork](https://forge.in.quineglobal.com/quine-global/plasma-desktop)
(`applets/kickoff/`, branch `quine-v<Plasma version>`).

## Layered packages

A system with packages layered on top of the image (layer-wizard,
`rpm-ostree install`) still updates: bootc refuses it ("Deployment contains
local rpm-ostree modifications"), so uupd updates it with `rpm-ostree
upgrade` instead, which keeps the packages on the new image. bootc also
leaves such a deployment's image out of `bootc status` and won't `upgrade
--check` it, so every script here asks `libexec/update-status` instead: it
gives bootc's status as is, or, with layered packages, the same shape built
from `rpm-ostree status`, with the registry's newest image from `skopeo
inspect`. A rollback there is `rpm-ostree rollback`.

## Layout

| Here | Installed as |
|---|---|
| `bin/quine-update` | `/usr/bin/quine-update` |
| `qml/Main.qml` | `/usr/share/quine-linux/quine-update/Main.qml` |
| `libexec/update-*` | `/usr/libexec/quine-linux/update-*` |
| `systemd/*.service`, `*.timer` | `/usr/lib/systemd/system/` (`quine-update-check.timer` enabled by a preset) |
| `systemd/uupd.*.d/*.conf` | `/usr/lib/systemd/system/uupd.*.d/` |
| `desktop/com.quineglobal.SystemUpdate.desktop` | `/usr/share/applications/` |
| `desktop/quine-update-confirm.desktop` | `/etc/xdg/autostart/` |
| `packaging/quine-update.spec` | the RPM |

The paths are the ones these files had in quine-linux's overlay, so nothing
that calls them changed.

## Building

`.forgejo/workflows/rpm.yml`, on each push to `main`: the shared
[app-build](https://forge.in.quineglobal.com/quine-global/app-build) action
(kind `noarch`) packages it and uploads it to the forge's `quine` RPM group,
which quine-linux's image installs it from. Nothing to compile.

## System Update: `quine-update`

The one way to update. The start menu's **System Update** and Kickoff's
update bar (**Update Now**) both open `quine-update`
(`bin/quine-update`, its window in `qml/Main.qml`): a Kirigami app, in
Python with Fedora's PyQt6 (`python3-pyqt6`, built against Fedora's own Qt),
so it looks like the rest of KDE and adds only the bindings. It shows this computer's version and what `update-check` last
found, and the one thing to do about it:

- **Update Now**: starts `uupd.service` (system and apps), with the checks
  below, and shows it as it goes: a progress bar for the whole run, the
  step it's on (with bootc's bytes downloaded), the version it's updating
  from and to, and its log; then whether it finished, failed or was
  skipped. The bar comes from uupd's `--json` log: `progress`/`total` is
  modules done, and the system module's `step_progress` counts within its
  share (uupd carries that number into later modules, so its own `overall`
  jumps ahead; we don't use it). Without access to the system log, the bar
  just moves. Closing the window doesn't stop the update; opening it again
  picks it back up. The bar runs `quine-update --update-now` (also the
  desktop entry's action), which opens the window and starts it.
- **Restart**, when the newest version is downloaded: Plasma's restart, so
  apps can save. If a newer one came out since, it's Update Now again, which
  replaces the downloaded one: an update always goes straight to the newest
  version.
- **Check for Updates**: runs `quine-update-check.service`.
- **Switch to Production…** / **Switch to Canary…**: the release channel
  (below).
- **Roll Back…**, when there's a previous version: `update-rollback`.
- **Details** (in the menu): `rpm-ostree status`.

**No password to check or update.** Check for Updates and Update Now
start their units through systemd, which asks polkit;
`polkit/50-quine-update.rules` (in `/usr/share/polkit-1/rules.d/`) lets
them through for someone at the computer (a local, active session): the
check for anyone, as the update bar's timer never asked either; the
update for administrators (`wheel`), as Fedora's own rule lets them run
`rpm-ostree upgrade`. Anyone else, or over SSH, is still asked, and so is
Roll Back (`pkexec`), and switching channel, for everyone. Aurora's own System Update (`ujust update`)
is hidden (quine-linux's `Containerfile`). Over SSH, `quine-update` prints the same steps
to run by hand.

**Channels.** Quine Linux has two (quine-linux's README, "Channels"):
**Canary**, every build, and **Production**, the ones promoted from it. A
computer follows one by the image tag it updates from, `canary` (or its old
name, `latest`) or `production`. Switching starts
`quine-update-channel@<channel>.service`, which runs `update-channel`: it
checks there's room, points the system at the channel's tag and downloads its
newest version for the next restart (`bootc switch`, or `rpm-ostree rebase`
with layered packages, keeping them), and keeps checking signatures if the
system did. The window shows it like an update. Switching back before that
restart just drops the download. Production's version is usually older than
Canary's, so switching to it is a downgrade of the system; `/etc`, `/var` and
home directories aren't touched. Without the window:

    sudo systemctl start quine-update-channel@production.service

**No nightly update.** Aurora's `uupd.timer` (every night at 04:00) is
skipped at boot unless `/etc/quine-linux/nightly-updates` exists
(`systemd/uupd.timer.d/50-quine-on-request.conf`): the system, and the Flatpak,
Homebrew and distrobox updates uupd does with it, change only when someone
runs System Update. The update bar (`quine-update-check.timer`, every 4
hours) is the reminder. Apps that update on launch still do (quine-linux's README, "App
updates on launch"). To have the nightly update back on one machine:

    sudo mkdir -p /etc/quine-linux && sudo touch /etc/quine-linux/nightly-updates
    sudo systemctl start uupd.timer

## Graceful updates: `update-confirm`, `update-rollback`, `update-skip-rejected`, `update-space-check`, `update-failed`

The system update (`uupd`, started by System Update) stages a new system
version in the background. These scripts, in `libexec/` (installed in `/usr/libexec/quine-linux/`), handle
the two ways that can go wrong.

**A new version that doesn't work:**
- On the first login into a new version, `update-confirm` asks "Quine Linux
  was updated from X to Y. Is everything working?" It's started by
  `desktop/quine-update-confirm.desktop` (in `/etc/xdg/autostart/`) and shown with `kdialog`.
  This is the same check layer-wizard does after layering a package.
- **Keep this update** records the version in
  `~/.local/state/quine-linux/confirmed-deployment`.
- **Ask me later** asks again at the next login.
- **Roll back** asks for confirmation, then runs `update-rollback` through
  `pkexec`, which asks for an admin password. That runs
  `bootc rollback --apply` (`rpm-ostree rollback` with layered packages)
  and restarts into the previous version. If the
  system image itself changed, it also records the image in
  `/var/lib/quine-linux/rejected-images`.
- A new install or new user isn't asked: their first login just records
  the current version.
- While layer-wizard has its own confirmation pending, `update-confirm`
  stays quiet, so there's never a double prompt.

**Not reinstalling a rejected image:** `update-skip-rejected` is an
`ExecCondition` of `uupd.service` (`systemd/uupd.service.d/60-quine-graceful.conf`).
It skips the run while the newest image is one someone rolled back
from. Updates resume by themselves once a newer image is published. Flatpak
updates are skipped on that run too, because uupd does both in one run.
`update-check` doesn't offer a rejected image in the update bar either
(`rejected: true`).

**Not enough disk space:** `update-space-check`, also an `ExecCondition`,
stops the run before it downloads anything if the new image won't fit. It
adds up the layers the ostree repo doesn't have yet (sizes from the
manifest), allows 1.5 times that for what
ostree writes (2.2 when nearly the whole image is new), and keeps 3% of the disk (at
least 1 GB) free. It's an estimate, on the careful side. If the image doesn't
fit, it first clears leftovers of earlier updates (`rpm-ostree cleanup -b`).
If that isn't enough, it records the failure with `needBytes` and `freeBytes`, and System
Update says how much space is needed, and offers to remove the previous
version (`update-remove-previous`, through `pkexec`), after asking. There are no retries, and app updates
are skipped on that run too. It runs again before each of uupd's own retries,
so an update that fills the disk partway isn't tried over and over. If it
can't tell (no network, not a container image), uupd runs as usual.

**Failed updates:** after uupd's own retries, `quine-update-failed.service`
(the unit's `OnFailure`) runs `update-failed`. It saves uupd's last errors,
and whether the disk was full, to
`/var/lib/quine-linux/last-update-failure.json`. `update-check` publishes
that as `lastFailure` in `update-status.json`, for the update bar. uupd
itself already notifies the user. A successful run deletes the file.
