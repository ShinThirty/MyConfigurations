# Migrating to a new Arch Linux machine

Runbook for standing this setup up on a fresh Arch install. The automated part
is `bootstrap.arch.sh` + `pkglist.arch`; everything else is listed here because
it can't be (or shouldn't be) checked into a public repo.

Rough order: **install Arch → repo → bootstrap → SSH keys → desktop → personal data → verify.**
After that, [section 10](#10-monthly-updates) keeps it current.

[SECURITY.md](SECURITY.md) has the security settings, by whether the machine
is a laptop or a desktop. Arch comes with no firewall, so its section 2 applies
either way.

> Scope note: this repo covers the shell, editors, terminal and CLI tooling.
> The **desktop** — Hyprland, waybar, rofi, swaync, greetd, fcitx5, theming,
> GUI apps, drivers — is installed and configured separately; its configs live
> in the `~/.dotfiles.git` bare repo (see [section 5](#5-the-hyprland-bare-repo)).
> `pkglist.arch` deliberately does not duplicate any of it.

---

## 1. Install Arch

Out of scope for this repo, but the decisions that matter downstream:

| Choice | What this setup assumes |
|---|---|
| Kernel | `linux-zen` on the current machine, with `linux-lts` as a fallback boot entry ([known gotchas](#7-known-gotchas)); any kernel works, just keep its `-headers` installed if you use DKMS drivers |
| Microcode | `amd-ucode` or `intel-ucode`, matched to the CPU |
| GPU | `nvidia-open-dkms` (Turing or newer) on the current machine — rebuilds on every kernel bump, so headers must stay in sync |
| Filesystem | Nothing in this repo cares, but `timeshift` snapshots assume Btrfs or an ext4 + rsync setup |
| User | A normal user in `wheel` with sudo. `bootstrap.arch.sh` refuses to run as root |

Get networking up and `sudo pacman -Syu` clean before going further.

**DNS** goes to Cloudflare over TLS. NetworkManager hands it to
systemd-resolved, which encrypts every lookup and checks the server's
certificate, and `/etc/resolv.conf` points at resolved, so the programs that
read it go through resolved too:

```sh
sudo systemctl enable --now systemd-resolved
sudo mkdir -p /etc/systemd/resolved.conf.d /etc/NetworkManager/conf.d
printf '[Resolve]\nDNS=1.1.1.1#cloudflare-dns.com 1.0.0.1#cloudflare-dns.com 2606:4700:4700::1111#cloudflare-dns.com 2606:4700:4700::1001#cloudflare-dns.com\nDNSOverTLS=yes\n' | sudo tee /etc/systemd/resolved.conf.d/dns-over-tls.conf
printf '[main]\ndns=systemd-resolved\n' | sudo tee /etc/NetworkManager/conf.d/10-dns.conf
sudo ln -sf ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
sudo systemctl restart systemd-resolved && sudo systemctl reload NetworkManager
```

`resolvectl status` then shows `+DNSOverTLS`. With `yes`, a network that
blocks port 853 has no DNS at all, which suits a desktop that stays home;
`opportunistic` falls back to plain lookups instead, and anyone in the path
can force that. The monthly update lists under Security systemd-resolved not
running, DNS over TLS not `yes` for it or for a link with DNS servers, or
`/etc/resolv.conf` not pointing at it.

---

## 2. Clone and bootstrap

```sh
sudo pacman -S --needed git
git clone --recursive git@github.com:ShinThirty/MyConfigurations.git ~/MyConfigurations
cd ~/MyConfigurations
./bootstrap.arch.sh
```

> The clone uses SSH, so either do [SSH keys](#3-ssh-keys) first, or clone over
> HTTPS and switch the remote afterwards:
> `git remote set-url origin git@github.com:ShinThirty/MyConfigurations.git`

`bootstrap.arch.sh` is idempotent and never overwrites an existing file. It:

1. Installs everything in `pkglist.arch` (`pacman -S --needed`; it only builds
   paru if the list has grown an `aur/` entry)
2. Checks out the `vim/` and `nvim/` submodules
3. Runs `setup_symlinks.sh` (`symlinks`, then `symlinks.linux`)
4. Enables the monthly update reminder ([section 10](#10-monthly-updates)) and
   the night light's timer (below)
5. Creates `~/.zshenv` and `~/.zshrc.local` if missing
6. Sets the login shell to `/usr/bin/zsh` via `chsh`
7. Runs `ya pkg install` for yazi plugins

Flags: `--no-pkg` to skip package installation, `--rust` to also install rustup,
`--aria2` to install aria2's config and systemd user units, `--voice` to
download the models for voice dictation, `--print-packages` to just dump the
parsed list. aria2 and voice dictation each leave a step for you, below.

Unlike the macOS script there is no `~/.zprofile` / PATH ordering step —
`/usr/bin` is the only bin dir that matters here, so nothing shadows anything.

**aria2** (`--aria2`). Copies `aria2.conf` and the tracker script into
`~/.config/aria2/`, and the systemd user units into `~/.config/systemd/user/`;
enabling them is left to you. It creates an empty `aria2.session` only if none
exists, so to resume unfinished downloads, copy the old machine's
`~/.config/aria2/aria2.session` there first — once aria2 runs, it rewrites the
file every minute. Then:

```sh
systemctl --user enable --now aria2.service
systemctl --user enable --now aria2_update_tracker.timer   # weekly tracker refresh
systemctl --user start aria2_update_tracker.service        # trackers now: the repo's aria2.conf has none
```

By hand, `aria2/linux/install.sh` only works from inside `aria2/linux/` (it
copies `../aria2.conf`), and from zsh: it writes to `$XDG_CONFIG_HOME/aria2`,
which only an interactive zsh exports, so from bash it would write to `/aria2`.
The flag takes care of both. Downloads go to `~/Downloads`; for incoming
BitTorrent peers, forward 6881–6999 on the router, and allow them in ufw
([SECURITY.md section 2](SECURITY.md#2-firewall)). `arch/update.sh` restarts
aria2 when an upgrade replaces its binary. The installed files are copies,
since the tracker refresh rewrites `aria2.conf`, and the same update brings
them back in line with the repo, keeping only the tracker and secret lines, so
a local edit to them doesn't last. The secret is the `rpc-secret=` line
`install.sh` adds, this machine's own, so that a web page can't drive aria2;
enter it in Aria2 Explorer ([SECURITY.md section 6](SECURITY.md#6-aria2s-rpc-secret)).

**Voice dictation** (`--voice`). Downloads the two models `voice-dictate` needs
into `~/.local/share/whisper.cpp/`: Whisper large-v3-turbo (574 MB), and the
Silero VAD model, without which silence comes out as confident filler text.
`pkglist.arch` installs whisper.cpp with its Vulkan backend and `wtype`, the
desktop brings `pw-record` and `notify-send`, `symlinks.linux` links the script
into `~/.local/bin`, and the SUPER+Z binding is in the Hyprland config, from the
bare repo ([section 5](#5-the-hyprland-bare-repo)). Then:

```sh
voice-dictate doctor   # dependencies, models, mic and GPU backend
```

**Night light.** KooL's waybar button and SUPER+N switch it by hand, through
`~/.config/hypr/scripts/Hyprsunset.sh`, at 4500K. `arch/nightlight.sh` switches
it through the same script, on at sunset and off at sunrise, so the button
shows what it did, and a click in between holds until the next sunrise or
sunset. `nightlight.timer`, linked in by `symlinks.linux`, runs it a minute
after login and every 15 minutes, so it switches within 15 minutes of sunset
or sunrise; `bootstrap.arch.sh` enables it, or by hand:
`systemctl --user enable --now nightlight.timer`. It goes by the lock
screen's weather location: KooL's `~/.config/hypr/UserScripts/Weather.py`
finds it from the IP address and keeps it in `~/.cache/open_meteo_cache.json`,
so the timer skips quietly until the weather first shows, and its first run
after that sets the night light for the time of day. Where the IP address puts
the machine somewhere else, as behind a VPN, write the location yourself, which
takes the weather's place: one line, latitude, then longitude, in decimal
degrees, north and east positive. One decimal place is plenty. It stays out
of this repo, since it's public:

```sh
mkdir -p ~/.config/nightlight
echo '51.5 -0.1' > ~/.config/nightlight/location   # your own
```

The monthly update checks the timer, the location and KooL's script
([section 10](#10-monthly-updates)).

**IdeaVim.** `symlinks` links `~/.ideavimrc`, which matters once a JetBrains
IDE is installed. Install the **IdeaVim** and **Which-Key** plugins from the
IDE's Marketplace: the config's `set which-key` needs the second for its
key-binding popup. The other plugins it loads (surround, commentary, NERDTree,
…) are built into IdeaVim.

**KeePassXC**, from `pkglist.arch`, doubles as the keychain, the Mac's
Keychain and Windows' Credential Manager, which Arch doesn't come with
([SECURITY.md section 7](SECURITY.md#7-helium-and-keepassxc)). It opens your
main database from tp-share, `/mnt/tp-share/Password/shinthirty.kdbx`, and
serves apps a second one, on the machine, through its Secret Service, where
they keep their secrets. Copy that database from the old machine with its
folder (section 6), or make it:

1. `mkdir -m 700 ~/.local/share/keepassxc`, then Database → New Database,
   with its own password, saved there as `login.kdbx`. KeePassXC names the
   database apps see after its file, and gh asks for `login` first.
2. Settings → Secret Service Integration: turn it on; it's off by default.
3. In the Login database, add two groups, `Secret Service` and `SSH`. Its
   Database Settings → Secret Service Integration: expose the `Secret Service`
   group, where apps keep their secrets; an entry outside it is out of their
   reach. The main database's: *Don't expose this database*.
4. Quit KeePassXC, run `keepassxc/apply-settings.sh`, and start it again. It
   merges `keepassxc/keepassxc.ini`, the settings every machine shares, into
   `~/.config/keepassxc/keepassxc.ini`, and `keepassxc/keepassxc_local.ini`
   into `~/.local/state/keepassxc/keepassxc.ini`: the tray icon, minimizing to
   it instead of quitting, no databases reopened or remembered, the lock after
   an hour unused, apps reading the Secret Service without a prompt, browser
   integration, searching every open database for a login, so
   KeePassXC-Browser fills from the main database whichever tab is active, and
   saves that write straight into the database file, after a copy of it in
   `~/.local/share/keepassxc/backup`. KeePassXC's other two saves fail on
   tp-share, and one of them deletes the share's database first
   ([section 7](#7-known-gotchas)).
5. The SSH keys' passphrases: SSH Agent integration and an entry per key in
   the `SSH` group ([SECURITY.md section 5](SECURITY.md#5-ssh-keys)).

`UserConfigs/user_startup.lua`, from the bare repo ([section 5](#5-the-hyprland-bare-repo)),
runs `keepassxc/start.arch.sh` at login, which starts `keepassxc --minimized`
with the main database and the Login one once waybar's tray is up: Qt looks
for a tray only when it starts. Login opens last, so it's the active tab,
whose database the Secret Service gives apps as the default for new secrets.
Both stay locked in the tray, and Login asks for its password when an app
asks for a secret. The monthly update checks this entry, and
`arch/kooldots-upgrade.sh --post-only` puts it back
([section 5](#5-the-hyprland-bare-repo)). SUPER+ALT+K, from
`UserConfigs/user_keybinds.lua`, runs `keepassxc/show.arch.sh`, which brings
up KeePassXC's window and focuses it, starting KeePassXC as at login when it
isn't running; `arch/kooldots-upgrade.sh --post-only` puts that bind back too. KeePassXC can't
read a locked database's settings, so until the main database is first
unlocked, apps see it as exposed too, and an app looking for a secret can ask
you to unlock it as well. Unlocked, it's out of their reach, and while its tab
is the active one apps have no default database, so switch back to Login's
tab before an app saves a new secret. When tp-share can't be reached at
login, KeePassXC opens Login alone; open the main database later with
Database → Open Database, since KeePassXC remembers none. Its tray icon is
Flat-Remix's green KeePassXC icon, and grey while locked, from
`~/.local/share/icons/Flat-Remix-Blue-Dark/panel/keepassxc-locked.svg` in the
bare repo: the theme's own locked icon is a thin white outline that vanishes
over a light wallpaper. A new Login database starts empty, so each app asks
for its secret again.
gh keeps its token in plain text when it finds no keychain, so run
`gh auth login` with the Login database unlocked and its tab active;
`gh auth status` then says `(keyring)`.

**Helium**, the browser. It's a GUI app: `paru -S helium-browser-bin`. Its
configuration is in `helium/`. `symlinks.linux` links `helium-browser-flags.conf`
into `~/.config/`. It sets `--force-dark-mode`, and
`--password-store=gnome-libsecret`, so Helium encrypts its cookies with a key
it keeps in the Login database (KeePassXC above). Helium reads the key when it
starts, and without it deletes every cookie it can't decrypt, which signs you
out of every site. It reads the key from the Secret Service's default
database, which KeePassXC moves to the active tab's, and to none when you
unlock the main database from its tab. So `helium/start.arch.sh` starts it: it
asks KeePassXC to unlock Login, makes Login the default, and then starts
Helium. Run
`helium/start.arch.sh --install`, which writes Helium's menu entry to
`~/.local/share/applications` with the script in its place; Super+B and links
from other apps open Helium through that entry too. `helium-browser` from a
terminal goes around it. `policies.json` force-installs KeePassXC-Browser and
Aria2 Explorer by extension ID alone, with no update URL, so Helium fetches them
through its own services, and turns on HTTPS-only browsing and encrypted DNS
([SECURITY.md section 7](SECURITY.md#7-helium-and-keepassxc)). Helium reads policies from
`/etc/chromium/policies/managed/`:

```sh
sudo install -d /etc/chromium/policies/managed
sudo ln -s ~/MyConfigurations/helium/policies.json /etc/chromium/policies/managed/helium.json
```

Then:

1. Start Helium, accept Helium services on its setup page, and close it. The
   extensions download through those services and install on the next start.
2. With Helium closed, run `helium/apply-preferences.sh`. It merges the settings
   no policy covers into the profile: Helium's layout and zen mode, the
   profile's name and avatar, the Classic theme, the fonts and page languages,
   and Google as the search engine. It also makes a new tab open
   `helium/newtab.html`, from the repo: a clock, your links, notes and a
   fortune. The page's links are in `links.js` in `~/.config/helium-newtab`
   ([section 6](#6-personal-data-to-bring-over)); `newtab.html`'s header has the
   format, and the monthly update lists links to add and drop
   ([section 10](#10-monthly-updates)). `helium/newtab-fortunes.sh` gives the
   page's cow its fortunes.
3. The theme, kitty's Gruvbox dark hard: in `helium://extensions`, turn on
   Developer mode, **Load unpacked** `helium/theme`, and turn Developer mode
   off again; Chromium keeps a theme on without it. After a change to its
   `manifest.json`, **Reload** on the theme's card applies it.
4. In KeePassXC: Settings → Browser Integration → Advanced → custom browser
   location, type Chromium, `~/.config/net.imput.helium/NativeMessagingHosts`.
   Then connect the extension, and in its settings, General → Passkeys, tick
   **Enable passkeys**. It's off by default, and without it a site's passkey
   request skips KeePassXC. The Passkeys card shows only while the extension
   is connected, since KeePassXC tells it its version then: with KeePassXC
   closed the settings page leaves the card out, so reload the page once it's
   connected.

`helium://policy` lists `ExtensionInstallForcelist`, and `helium://extensions`
shows both extensions.

---

## 3. SSH keys

The only secrets this migration covers. Copy these five files from the old
machine (USB or `scp` — **not** email or chat):

| File | What it's for |
|---|---|
| `~/.ssh/github` | GitHub auth (RSA 4096, no comment) |
| `~/.ssh/signing_key` | Git commit signing (ed25519) |
| `~/.ssh/signing_key.pub` | Referenced by `user.signingkey` in `git/gitconfig` |
| `~/.ssh/config` | Host→key mapping for github.com |
| `~/.ssh/allowed_signers` | Referenced by `gpg.ssh.allowedSignersFile` |

Fix permissions after copying — SSH refuses to use world-readable keys:

```sh
chmod 700 ~/.ssh
chmod 600 ~/.ssh/github ~/.ssh/signing_key ~/.ssh/allowed_signers ~/.ssh/config
chmod 644 ~/.ssh/signing_key.pub
```

Verify:

```sh
ssh -T git@github.com                  # "Hi ShinThirty! You've successfully authenticated"
git -C ~/MyConfigurations log --show-signature -1   # should say "Good git signature"
```

`~/.ssh/known_hosts` is not worth copying — it regenerates on first connect.

The keys have a passphrase. [SECURITY.md section 5](SECURITY.md#5-ssh-keys)
sets up an agent, which KeePassXC fills from its Login database when that
unlocks ([section 2](#2-clone-and-bootstrap)). Until then, ssh asks for the
passphrase, and a signed commit fails.

**Alternative to copying:** generate a fresh keypair and add it to GitHub. If
you do that for `signing_key`, you must also append the new public key to
`~/.ssh/allowed_signers` (and keep the old line, or past commits stop
verifying).

---

## 4. Git config

`symlinks` points `~/.gitconfig` at `git/gitconfig`, which is shared with macOS.
Nothing in it is macOS-specific.

Commit signing is SSH-based (`user.signingkey = ~/.ssh/signing_key.pub`,
`gpg.ssh.allowedSignersFile = ~/.ssh/allowed_signers`), so it works as soon as
section 3 is done — no GPG agent or keychain helper involved.

---

## 5. The Hyprland bare repo

The desktop config is **not** in this repo. It lives in a git bare repo at
`~/.dotfiles.git`, which tracks `~/.config/hypr` and the qt5ct and qt6ct
settings.

**It has no remote.** Nothing is pushed anywhere, so it has to be copied off the
old machine wholesale or it's gone:

```sh
# on the old machine
rsync -a ~/.dotfiles.git/ newbox:~/.dotfiles.git/

# on the new machine
git --git-dir=$HOME/.dotfiles.git --work-tree=$HOME config status.showUntrackedFiles no
git --git-dir=$HOME/.dotfiles.git --work-tree=$HOME checkout
```

The `cfg` alias (from `lib/after/tools.zsh`) activates as soon as
`~/.dotfiles.git` exists, so after a restarted shell it's just `cfg status`.

If `checkout` refuses because a file already exists, back the conflicting file
up and re-run — the repo's copy is the one you want.

Worth doing while you're here: give it a private remote so the next migration is
a `clone` instead of an `rsync`.

The desktop **packages** are a separate concern from the configs. Install the
session and its tools the way you normally do (Hyprland, waybar, rofi, swaync,
wlogout, cliphist, grim/slurp/swappy, greetd, fcitx5, the Qt/GTK theming stack,
GUI apps) — `pkglist.arch` intentionally leaves all of it out. `pacman -Qqe` on
the old machine is the honest checklist.

Add `inotify-tools`, which KooL's installer leaves out. KooL's
`scripts/LuaConfigWatch.sh` reloads Hyprland when a `.lua` file in
`~/.config/hypr`'s `lua/`, `configs/` or `UserConfigs/` is saved. With
`inotifywait` it waits for the save; without it, it rescans those folders every
second for the whole session. It looks for `inotifywait` when it starts, so a
new install takes effect at the next login.

**Upgrading KooL's Hyprland setup.** `~/.config/hypr` started as KooL's
Hyprland-Dots, installed by the `~/Arch-Hyprland` installer. Upgrade them with
`arch/kooldots-upgrade.sh`, not KooL's `copy.sh --express-upgrade` alone: that
replaces qt5ct, qt6ct and yazi, which this repo and the bare repo own, undoes
two waybar fixes, keeps `UserScripts/` as first installed, and installs a
second Oh My Zsh beside sheldon's. Scripts there that were never edited go on
reading files from where KooL kept them then, so RofiBeats (SUPER+SHIFT+M)
and the calculator (SUPER+ALT+C) show unstyled. The script backs up first (a
tarball and a bare-repo tag), runs the upgrade, puts all of that back, brings
the unedited `UserScripts/` copies up to KooL's current ones (removing those
KooL ships in `scripts/`, and pointing its shortcuts and waybar buttons
there), re-adds this machine's Hyprland settings if they're missing (the
SUPER+Z dictation binding among them) and KeePassXC's start at login if it's
missing or differs, and checks that the config loads.
`--post-only` runs just the repairs and checks. It's safe to rerun, and worth a
run after a fresh KooL install too, since the installer replaces the same
files; what it can't fix, it lists at the end.

---

## 6. Personal data to bring over

None of this is in the repo. Decide case by case what you actually still need.

> This repo is public, so the table below is deliberately generic. Work through
> it against the actual dotfiles in `$HOME` on the old machine — `ls -A ~` and
> `ls ~/.config` are the real checklist.

| What | Notes |
|---|---|
| Password manager database | KeePassXC opens it from the network share, `/mnt/tp-share/Password/shinthirty.kdbx`, so there's nothing to copy. `keepassxc/sync.sh` is the Mac's: a read-only copy for a laptop away from home, which the desktop doesn't need. |
| KeePassXC's Login database | `~/.local/share/keepassxc/login.kdbx`, with its folder: the keychain ([section 2](#2-clone-and-bootstrap)). Copy it, or make a new one, and each app asks for its secret again. |
| Broker / API credential file | Plaintext keys. Copy directly, never into this repo. Rotating them as part of the move is the safer play. |
| Trading working dir | Local SQLite DB plus scratch subdirectories. |
| `~/.aws/config` | Profile definitions only, no secrets. Copy it, then re-authenticate; the `login/cache` and `cli/cache` dirs are disposable. |
| `~/.claude/settings.json` | Claude Code prefs, including `"env": { "DISABLE_AUTOUPDATER": "1" }`, which stops its own update checks — it comes from the AUR, so the monthly `paru -Syu` handles updates, and the monthly update puts the key back if it goes missing ([section 10](#10-monthly-updates)). `projects/`, `sessions/`, `history.jsonl` are per-machine history — copy only if you want it. This repo's memory comes from ferry (below). |
| `~/.config/net.imput.helium` | Helium's profile: logins (cookies), history, site data. Copy it whole with Helium closed at both ends. The logins come back only with the Login database above: Helium encrypts its cookies with a key it keeps there, the `Chromium Safe Storage` entry ([section 2](#2-clone-and-bootstrap)). |
| `~/.config/helium-newtab/links.js`, `ignore` | The links on Helium's new tab page ([section 2](#2-clone-and-bootstrap)), and the sites the monthly update never suggests one for. The page's notes are in Helium's profile, so they come with it. |
| `~/Music/playlists/` | Plain-text playlists the `music` function reads. Small, easy to forget. |
| `~/.local/share/nvim/sessions`, shada | Optional editor state. |
| `~/.zsh_history` | Optional, along with the fzf history dir. |
| `~/.config/hypr` | Comes from the bare repo above, not from a manual copy. |

**Claude's memory for this repo** comes from the hub on tp-share, through
[ferry](https://github.com/ShinThirty/ferry) and `ferry.toml`, not from the old
machine. With the share mounted and no Claude Code session open in the repo:

```sh
uv tool install git+https://github.com/ShinThirty/ferry
# the key goes at ~/.config/ferry/myconfigurations/identity (folder 700, file 600),
# from the USB stick, never through the share
ferry enroll myconfigurations --hub /mnt/tp-share/myconfigurations-hub --dest ~/MyConfigurations
```

Then start Claude Code in the repo and approve its hooks: each session start
pulls the memory and each end pushes it. A machine that already had memory for
the repo finds it moved aside, as `memory.pre-ferry-<stamp>` beside the memory
folder under `~/.claude/projects/`. Have Claude fold it in, run `ferry`, and
delete the old folder once it's in.

**Regenerate rather than copy:** `~/.rustup`, `~/.cargo`, `~/.npm`, `~/.cache`,
`~/.local/share/sheldon`, `~/.local/share/nvim`, `~/.local/share/yazi`,
`~/go/pkg`. These are caches and toolchains that rebuild themselves.

---

## 7. Known gotchas

**`chsh` doesn't apply to the current session.** `bootstrap.arch.sh` sets the
login shell, but you stay in bash until the next login. `exec zsh` to try it
immediately; log out and back in to make it stick for the display manager too.

**Go tools are not in `pkglist.arch`.** The macOS `Brewfile` lists five
`go "..."` entries (gopls, goimports, dlv, golangci-lint, gofumpt) that nvim's
Go setup runs. `arch/update.sh` installs and updates that list
([section 10](#10-monthly-updates)), so its first run doubles as the install. By
hand it's the same everywhere:

```sh
go install golang.org/x/tools/gopls@latest      # and the rest of the Brewfile list
```

They land in `$(go env GOPATH)/bin`, which the generated `~/.zshrc.local` puts
on PATH.

**`~/.config/yazi/package.toml` drift.** `setup_symlinks.sh` skips paths that
already exist, so if a real file is there from an older setup the symlink is
never created and `ya pkg install` uses stale plugin pins. On the current Linux
box `yazi.toml` and `theme.toml` are symlinks but `package.toml` is not — delete
it and re-run `setup_symlinks.sh`, then `ya pkg install`.

**DKMS drivers and kernel upgrades.** `nvidia-open-dkms` needs the matching
`linux-zen-headers` present *before* the kernel package upgrades, or you reboot
into a machine with no GPU driver. Keep both in the same `pacman -Syu`. If a zen
upgrade breaks the driver build anyway, boot the fallback. `linux-lts` and
`linux-lts-headers` are installed too, and the menu entry
`/boot/loader/entries/arch-lts.conf` is `arch.conf` with `linux-zen` swapped for
`linux-lts`. Keep the two `options` lines the same.

**Bluetooth is off on purpose.** Since the Windows reinstall, the onboard
MediaTek MT7925's Bluetooth (USB `0e8d:0717`) often stops answering the Linux
driver's setup. On each boot that hit it, the timeout held up udev, and with it
`/boot` and `systemd-rfkill`, for 15 s or more. It also tripped up the onboard
audio on the same USB controller. Bluetooth isn't used on Arch, so
`/etc/modprobe.d/no-bluetooth.conf` holds `blacklist btusb` and
`bluetooth.service` is disabled. If you need Bluetooth here, delete the file and
re-enable the service, and expect the stalls back.

**The USB DAC stalls the initrd without a quirk.** The `UAC1 DAC` (`1852:5110`)
doesn't answer a 255-byte string-descriptor read. The kernel waited out its 5 s
timeout on every boot, every later device on the same USB controller waited
behind it, and the switch to the real root waited for them all.
`usbcore.quirks=1852:5110:a` on the boot entries' `options` lines makes the
kernel skip that read. To check a quirk without rebooting:
`echo 1852:5110:a | sudo tee /sys/module/usbcore/parameters/quirks`, then replug the
device and read `journalctl -k`.

**The onboard audio is off in the BIOS.** Since the Windows reinstall, the
motherboard's USB audio (`26ce:0a08`, the rear and front jacks) makes Linux's
audio driver wait about 5 s while it sets the device up, and the GPU driver and
the rest of USB setup wait behind it. Sound goes through the USB DAC anyway. A
BIOS flash turns the onboard audio back on. To see which USB device stalls, time
each one's reconnect: `echo 0`, then `echo 1`, to
`/sys/bus/usb/devices/<port>/authorized`.

**Fingerprint: hyprlock needs its own PAM file.** The reader is a DigitalPersona
U.are.U 4500 (`05ba:000a`); enroll two fingers with `fprintd-enroll -f
left-index-finger` and `-f right-index-finger`. For `sudo`, polkit and login,
`/etc/pam.d/system-auth` has `pam_fprintd` added after `pam_systemd_home`,
whose jump grows by one to step over it:

```
-auth      [success=3 default=ignore]  pam_systemd_home.so
auth       [success=2 default=ignore]  pam_fprintd.so timeout=10
```

PAM asks one module at a time, so the password prompt only comes once
`pam_fprintd` gives up. `timeout=10` makes that 10 s rather than the default 30.

hyprlock reads the reader itself (the `auth { fingerprint { enabled = true } }`
block in `~/.config/hypr/hyprlock.conf`, which KooL's upgrade keeps), so its PAM
file must not run `pam_fprintd` too. The two race for the reader at every lock,
and hyprlock never retries a claim it loses. The packaged `/etc/pam.d/hyprlock`
only includes `login`, which ends in `system-auth`. Replace it with that stack
minus `pam_fprintd`:

```
auth       required                    pam_shells.so
auth       requisite                   pam_nologin.so
auth       required                    pam_faillock.so      preauth
-auth      [success=2 default=ignore]  pam_systemd_home.so
auth       [success=1 authtok_err=die default=bad]  pam_unix.so  try_first_pass nullok
auth       [default=die]               pam_faillock.so      authfail
auth       optional                    pam_permit.so
auth       required                    pam_env.so
auth       required                    pam_faillock.so      authsucc
```

`authtok_err=die` matters too. A fingerprint unlock cancels the password prompt
hyprlock was waiting on, and without it faillock counts that as a failed
attempt. Three fingerprint unlocks in 15 minutes then locked the password out
for 10, `sudo` included. A wrong password still counts. pacman keeps the edited
file across hyprlock updates and puts its own beside it as a `.pacnew`.

The reader still drops out in two cases, both hyprlock's to fix. After 3 minutes
of a lock, libfprint pauses any reader that has been scanning that long ("Device
disabled to prevent overheating" in `journalctl -u fprintd`), and hyprlock gives
up on it for that lock. After a suspend, the reader reconnects as a new device
and hyprlock keeps talking to the old one. Type the password then. The fix is
hyprlock [PR #962](https://github.com/hyprwm/hyprlock/pull/962), not merged as
of October 2026: it adds `auth:fingerprint:inactive_timeout`, which releases the
reader while you're away and claims it again on input. Once a release has it,
set it under hypridle's 30 s screen-off, to about 25.

**GitHub key is RSA.** `~/.ssh/github` is a 4096-bit RSA key with no comment.
Still accepted by GitHub, but a good moment to rotate to ed25519.

**Qt apps can't save a new file onto tp-share.** The kernel's SMB client opens
an unnamed temporary file on `/mnt/tp-share` (`O_TMPFILE`), but giving it a name
fails with *Permission denied*. Qt's safe save, `QSaveFile`, takes that route
whenever the open works, so every save through it fails there, and so does
Qt's copy or move of a file onto the share. `cp`, `mv` and hard links from the
shell work, so it looks like a permissions problem on the share and isn't one.
It's why KeePassXC writes straight into its database file (step 4 of
[section 2](#2-clone-and-bootstrap)): its safe save fails, and its
*Temporary file moved into place* deletes the share's database, then fails to
move the new one there, which it leaves as `/tmp/KeePassXC.XXXXXX`, gone at the
next boot. To tell whether a folder on the share still has it, a
`PermissionError` from this:

```sh
python3 -c 'import os,sys; fd=os.open(sys.argv[1], os.O_TMPFILE|os.O_RDWR, 0o600); os.link(f"/proc/self/fd/{fd}", sys.argv[1]+"/.tmpfile-test")' /mnt/tp-share/Password \
  && rm /mnt/tp-share/Password/.tmpfile-test
```

---

## 8. Verification

```sh
exec zsh                                  # sheldon fetches plugins on first run
which fzf fd rg eza bat zoxide yazi delta gitui sheldon
ls -la ~/.zshrc ~/.gitconfig ~/.config/nvim ~/.config/kitty   # all symlinks into the repo
echo $DOTFILES                            # /home/<you>/MyConfigurations

# anything from pkglist.arch that didn't make it
for p in $(./bootstrap.arch.sh --print-packages); do
  pacman -Qq "${p#aur/}" >/dev/null 2>&1 || echo "missing: $p"
done
```

Then:

- `nvim` — lazy.nvim installs plugins on first launch; `:checkhealth` after
- `vim +PlugInstall +qa`
- `tmux` — prefix keys and gruvbox theme active
- `gitui` in a repo — gruvbox theme, vim keys
- `y` — yazi opens, previews render, and the shell follows its cwd on quit
- `keys` — opens the cheatsheet
- `music` — playlist picker comes up (needs `~/Music/playlists/`)
- `git commit` on a scratch change, then `git log --show-signature`
- `cfg status` — the Hyprland bare repo is wired up

---

## 9. Decommissioning the old machine

1. Confirm the `~/.dotfiles.git` bare repo made it across — it has no remote
2. Push or copy any unpushed work in local git repos
3. Remove the old SSH keys from GitHub **if** you rotated instead of copying
4. Rotate the broker/API keys if the old disk isn't being wiped immediately
5. Wipe the disk (`shred`/`blkdiscard`, or a full-disk encryption key destroy)

---

## 10. Monthly updates

Attended, once a month. Arch has no release day of its own, so the reminder
shares Windows' due date, the day after Patch Tuesday, and one sitting covers
both systems. Day-to-day `paru` runs carry on as before; this is the sweep for
what they don't reach.

**The reminder.** `bootstrap.arch.sh` enables it. On an install that predates
it, once `setup_symlinks.sh` has linked the units in from `symlinks.linux`:

```sh
systemctl --user enable --now update-reminder.timer
```

From the due date until `update.sh` next runs, it shows a notification two
minutes after login, and at noon for a session left open, at most once a day.
It stays on screen until dismissed, and **Update now** opens kitty running the
update. Both scripts keep their state in `~/.local/state/monthly-update`.

**The update.** From a terminal, as your normal user:

```sh
~/MyConfigurations/arch/update.sh
```

It refreshes the mirrorlist with reflector, runs `paru -Syu` (Arch news first),
restarts aria2 if an upgrade (this one or a day-to-day `paru`) replaced its
binary, and walks through new `.pacnew` files with `pacdiff`. Outside pacman
it runs `rustup update`, `go install` for the Brewfile's `go` lines,
`uv python upgrade`, `uv tool upgrade --all`, `sheldon lock --update`, vim-plug's `PlugUpgrade` and
`PlugUpdate`, nvim's `Lazy! sync` and `MasonToolsUpdateSync` (headless; the parsers rebuild
themselves the next time nvim starts), and `ya pkg upgrade`, and brings
aria2's installed copies back in line with the repo (restarting aria2 if its
config or unit changed). Then it checks for a newer GE-Proton and a newer release of KooL's Hyprland-Dots, that Hyprland still loads `~/.config/hypr`, that ufw is on, LLMNR off and each SMB share signed with its login readable only by root, that DNS goes over TLS, that KeePassXC's Secret Service is on, its other settings are `keepassxc/keepassxc.ini`'s and `keepassxc_local.ini`'s, and Hyprland starts it at login with both databases, that gh's token isn't in plain text, that a new tab in Helium opens `newtab.html` and Helium's menu entry starts it once Login is unlocked, that the night light follows the sun, that systemd-boot is still first in the boot order,
failed units, orphans and AUR packages that were deleted, turns Claude Code's
own update checks back off if `~/.claude/settings.json` has lost
`DISABLE_AUTOUPDATER`, compares Helium's new tab links with the sites you
open, and runs the cleanup below. It ends with what's left, which is some of:

- **Reboot** after a kernel or NVIDIA driver upgrade. The running kernel's
  modules are gone, and GPU programs (Steam, `voice-dictate`'s Vulkan backend)
  fail until the loaded module matches the userspace again. The same goes for
  a day-to-day `paru` that brings either in
- **`.pacnew` files you skipped**: `DIFFPROG='nvim -d' pacdiff --sudo`
- **tmux**: the server keeps running the old version until its last session
  ends, or `tmux kill-server`
- **Reset** the boot order if Windows Update put Windows Boot Manager first:
  `sudo bootctl install` puts systemd-boot back
  ([MIGRATION.windows.md section 4](MIGRATION.windows.md#4-restoring-arch-boot)).
  pacman resets nothing itself, since it writes a `.pacnew` rather than
  replace a config you changed. Or a KeePassXC setting that's no longer
  `keepassxc/keepassxc.ini`'s or `keepassxc_local.ini`'s: quit KeePassXC and rerun
  `keepassxc/apply-settings.sh` ([section 2](#2-clone-and-bootstrap)). Or
  KeePassXC's start at login missing from `user_startup.lua`, or different:
  `arch/kooldots-upgrade.sh --post-only` puts it back. Or a new tab in Helium
  that doesn't open `newtab.html`: close Helium and rerun
  `helium/apply-preferences.sh` ([section 2](#2-clone-and-bootstrap)). Or
  Helium's menu entry missing, or behind an update to Helium's own: run
  `helium/start.arch.sh --install`
- **Go tools the Brewfile doesn't list.** `go install` never removes anything,
  so binaries from older lists sit in `~/go/bin` and never update. Delete them
  or add them to the Brewfile
- **GE-Proton**: add the new release in ProtonUp-Qt. Games that pin a version
  by name need switching to it in Steam
- **KooL's Hyprland-Dots**: a new release, for `arch/kooldots-upgrade.sh`
  when you have time for it, then a logout ([section 5](#5-the-hyprland-bare-repo)).
  Or `Hyprland --verify-config` failing on `~/.config/hypr`, usually after
  pacman upgraded Hyprland: the errors are above the list, and a newer KooL
  release may fix them
- **Security**: ufw off or not installed, LLMNR on, an SMB share in
  `/etc/fstab` without `sign` or with a login you can read without root,
  sshd taking passwords or listening on IPv6, a ufw rule letting port 22 in
  from any network, DNS that can go out in plain text, or ssh stopping at its
  config or offering a key exchange that isn't post-quantum first
  ([section 1](#1-install-arch),
  [SECURITY.md section 12](SECURITY.md#12-what-the-monthly-update-checks))
- **aria2**: a unit that isn't enabled: `systemctl --user enable --now` it
  ([section 2](#2-clone-and-bootstrap)); or a config without an RPC secret
  ([SECURITY.md section 6](SECURITY.md#6-aria2s-rpc-secret))
- **nvim**: a plugin `Lazy! sync` couldn't update, a mason package that's
  still behind (`:Mason`, then `U`), or an nvim stopped for running past its
  time limit (10 minutes; 2 for mason's check)
- **vim**: a plugin `PlugUpdate` couldn't update
- **Commit vim-plug** if `PlugUpgrade` replaced `vim/autoload/plug.vim`: in the
  vim submodule, then the submodule in the repo
- **Commit `yazi/package.toml`** if `ya pkg upgrade` moved its revisions. It
  only reaches the repo through its symlink, so the [section 7](#7-known-gotchas)
  drift blocks this step until it's fixed
- **`ya pkg install --discard`** if `ya pkg upgrade` aborted over a plugin
  you never modified. A bump committed on another machine changes the
  recorded hashes, so the plugins still deployed here look locally edited.
  Then run `ya pkg upgrade` again
- **An old uv Python a venv still uses.** The cleanup keeps it and names the
  venv. Recreating the venv moves it onto the minor-version link, and next
  month's cleanup removes the old Python
- **Night light**: no location from the weather or the file,
  `nightlight.timer` not running, or KooL's `Hyprsunset.sh` gone after an
  upgrade; each says what to do
  ([section 2](#2-clone-and-bootstrap))
- **Claude Code**: `~/.claude/settings.json` isn't valid JSON, so the script
  couldn't turn its update checks back off. Fix it and run the update again
- **Helium's new tab**: sites you opened on 4 or more days of the last 30 that
  no link goes to, and links you haven't opened in 90 days. Edit
  `~/.config/helium-newtab/links.js`, or put a site you never want suggested
  in `ignore` next to it, one a line; its subdomains go with it
  ([section 2](#2-clone-and-bootstrap))

**The cleanup.** `update.sh` ends with it, and it asks nothing.
`go clean -modcache` empties the Go module cache. Go never prunes it, so it
keeps every version ever downloaded (the first run found 44 of
`golang.org/x/tools`), and each month's `go install @latest` adds another set.
Go projects download what they need again on their next build. The uv Pythons
that `uv python upgrade` replaced are uninstalled: venvs point at the
minor-version link, which moved to the new release, so only a venv made against
the old one directly needs it. `uv cache prune` drops unused uv cache entries.
Run `~/MyConfigurations/arch/cleanup.sh` on its own to free the space sooner.

Left out because they look after themselves: the journal (journald caps it),
`/var/tmp` and coredumps (systemd-tmpfiles), `/tmp` (a tmpfs), and Go's build
cache and Cargo's download cache, which trim themselves. paru deletes its build
folders when `~/.config/paru/paru.conf` has `CleanAfter`. The pacman cache is
pruned by `paccache.timer`, but only once it's set up. On a new install,
`sudo systemctl edit paccache.service` and add:

```ini
[Service]
ExecStart=
ExecStart=/usr/bin/paccache -rk2
ExecStart=/usr/bin/paccache -ruk0
```

then `sudo systemctl enable --now paccache.timer`. Weekly, it keeps the two
newest versions of each installed package, enough to downgrade one, and deletes
the downloads of packages that were removed.

**Adding to it.** Each tool is a step file with an update, a cleanup or both:
`unix/steps/` for what macOS runs too, `arch/steps/` for Arch's own.
`unix/runner.zsh` explains the format and the numbering.

**Firmware.** The BIOS is checked from Windows
([MIGRATION.windows.md section 15](MIGRATION.windows.md#15-monthly-updates)).
Microcode, `linux-firmware` and the NVIDIA driver come through pacman.

**Not in the script:** Steam updates itself and its runtime. `reflector.timer`
stays off, because the script refreshes the mirrorlist itself, with the
arguments it was first generated with. `/etc/xdg/reflector/reflector.conf` has
different ones and isn't used.
