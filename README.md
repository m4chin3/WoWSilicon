<p align="center">
  <img src="Sources/WoWSiliconSwift/Resources/Icons/turtlesilicon_icon.png" alt="WoWSilicon icon" width="96" height="96">
</p>

<h1 align="center">WoWSilicon</h1>

<p align="center"><b>Unofficial fork by m4chin3</b><br>Based on WoWSilicon 3.2.2</p>

> [!IMPORTANT]
> **This is a fork, not the original WoWSilicon.** It is maintained separately
> from the [original project](https://github.com/WoWSilicon/WoWSilicon) and has
> its own builds. Please report problems
> [here](https://github.com/m4chin3/WoWSilicon/issues), not to the original
> project.

Play older World of Warcraft clients on Apple Silicon Macs. This fork adds
Whitemane’s Mists of Pandaria client and fixes for Wrath.

**No telemetry.** The launcher does not report anything about you, your Mac or
your games.

1. [Install WoWSilicon](#1-install-wowsilicon)
2. Set up your server: [Whitemane](#2-whitemane) or [Warmane](#3-warmane)
3. [If something goes wrong](#if-something-goes-wrong)

## You need

- An Apple Silicon Mac with macOS 26.2 or later
- Rosetta. If it is missing, run `softwareupdate --install-rosetta` in Terminal.
- An account on your server and enough disk space for its game client.
  WoWSilicon does not include a client.

## 1. Install WoWSilicon

1. Download the DMG from the [latest release](https://github.com/m4chin3/WoWSilicon/releases/latest).
2. Open it and drag WoWSilicon to Applications. This replaces the original
   WoWSilicon if you have it. Your profiles and settings carry over.

   > Coming from the original 3.3.0 preview? Move `~/WoWSilicon` aside first.
   > It uses a different Wine bottle.

   <img src="docs/assets/setup/install.png" alt="The open disk image with WoWSilicon and the Applications folder" width="560">

3. The app is not notarized by Apple, so macOS blocks it at first. Open Terminal,
   paste this and press Return:

   ```sh
   xattr -cr /Applications/WoWSilicon.app
   ```

   It removes the download quarantine from this one app.
4. Open WoWSilicon.

The first time you start a game, Wine sets itself up, so it takes longer. If a
**Wine Mono Installer** window appears, click **Install**. It is a
download of about 83 MB. MTLD3D and Wine itself are already in the app.

## 2. Whitemane

These steps cover two realms: **Stormstout** (Mists of Pandaria) and
**Frostmourne** (Wrath of the Lich King). The numbers in the pictures match the
steps.

### Install the game

1. Get the macOS launcher from [whitemane.gg](https://whitemane.gg/en/play),
   install it and log in.
2. Select your realm at the top.
3. Install the game with the big button at the bottom left and wait for the
   download to finish. The button then says **How to Play**. You can ignore that,
   because you start the game from WoWSilicon.

<p>
  <img src="docs/assets/setup/whitemane-stormstout.png" alt="The Whitemane launcher on the Stormstout page, with the realm tab and the bottom left button marked" width="49%">
  <img src="docs/assets/setup/whitemane-frostmourne.png" alt="The Whitemane launcher on the Frostmourne page, with the realm tab and the bottom left button marked" width="49%">
</p>

Keep using the Whitemane launcher for game updates.

### Mists of Pandaria

<img src="docs/assets/setup/mop-ready.png" alt="A MoP profile that is ready to play, with the plus button, Set/Change and Play marked" width="480">

1. In WoWSilicon, click **+**, or **Create Profile…** if this is your first profile.
2. Enter a name, choose **PandaSilicon (5.4.8)** and click **Create**.

   <img src="docs/assets/setup/create-profile.png" alt="The Create Profile window with the name, PandaSilicon and Create marked" width="358">

3. WoWSilicon usually finds the game by itself. If **Game Path** says **Not set**,
   click **Set/Change** and choose `Wow-64-rebuffed.exe`, not `Wow-64.exe` or
   `Wow.exe`.

   <img src="docs/assets/setup/choose-client.png" alt="The file window with Wow-64-rebuffed.exe and Choose marked" width="560">

   > Whitemane’s default folder is hidden in Finder. In the file window press
   > <kbd>⇧⌘G</kbd> and enter `~/Library/Games/Whitemane`.

4. When it says **Ready**, click **Play**.

### Wrath of the Lich King

<img src="docs/assets/setup/wrath-patched.png" alt="A patched Wrath profile, with the plus button, Set/Change, Patch, Options and Play marked" width="480">

1. Click **+** or **Create Profile…**. Enter a name, choose
   **WrathSilicon (3.3.5a)** and click **Create**.
2. Click **Set/Change** and choose `Wow.exe` in the `FrostmourneRebuffed` folder.
   To get to the default folder, press <kbd>⇧⌘G</kbd> and enter
   `~/Library/Games/Whitemane`.
3. Click **Patch** and wait for **Applied**. This adds the files the game needs
   to run on your Mac to its folder. **Unpatch** reverts it.
4. Open **Options → General** and turn on **Whitemane Rebuffed compatibility**.
   It fixes distorted HD character models and gear.

   <img src="docs/assets/setup/rebuffed-compatibility.png" alt="Options with Whitemane Rebuffed compatibility turned on and marked" width="600">

5. Click **Play**.

## 3. Warmane

These steps are for Wrath of the Lich King.

1. Download the Wrath client from [warmane.com/download](https://www.warmane.com/download).
   Magnet links need a BitTorrent app. Use the Windows client, the one with
   `Wow.exe`, not a Mac version.
2. Move the finished game folder where you want to keep it, for example `~/Games`.
3. In WoWSilicon, click **Create Profile…** or **+**. Enter a name, choose
   **WrathSilicon (3.3.5a)** and click **Create**.
4. Click **Set/Change** and choose `Wow.exe` in the game folder. Do not choose
   `Launcher.exe`.
5. Click **Patch** and wait for **Applied**. The window looks the same as in the
   [Whitemane Wrath steps](#wrath-of-the-lich-king).
6. Only if the client came from somewhere else: open **Options → Realmlist** and
   set the server address to `logon.warmane.com`.
7. Click **Play**. Log in with your Warmane account name, not your email address.

## If something goes wrong

- **macOS says the app is damaged or can’t be checked.** Run the `xattr` command
  from [step 1](#1-install-wowsilicon) again. You need it after every new download.
- **Play is greyed out.** Check that **Game Path** is set. A Wrath profile also has
  to say **Applied**, and a MoP profile **Ready**.
- **It says “Use PandaSilicon”.** The profile points to a MoP client. Create a
  **PandaSilicon (5.4.8)** profile instead.
- **The game crashes or does not start.** Open **Options → General → Open Logs**,
  or **MoP Logs** in the main window for MoP. Then
  [open an issue](https://github.com/m4chin3/WoWSilicon/issues) here, not on the
  original project. Check logs for personal details before you attach them.

## Privacy and network use

There is no telemetry, crash reporting or automatic update check. See
[what uses the network](docs/reference.md#privacy-and-network-use).

## More

- [Reference](docs/reference.md): graphics options, launcher apps, the menu bar
  item, logs, settings and building from source
- [Compatibility notes](docs/compatibility-fixes.md): what the fixes do, with
  sources and limitations
- [Credits](docs/reference.md#credits)

WoWSilicon is not affiliated with or endorsed by Blizzard Entertainment,
Whitemane or Warmane. See the [disclaimer](docs/reference.md#disclaimer).
