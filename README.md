<h1 align="center">
  <br>
  <a href="http://theboring.name"><img src="https://framerusercontent.com/images/RFK4vs0kn8pRMuOO58JeyoemXA.png?scale-down-to=256" alt="Boring Notch" width="150"></a>
  <br>
  Boring Notch
  <br>
</h1>


<p align="center">
  <a title="Crowdin" target="_blank" href="https://crowdin.com/project/boring-notch"><img src="https://badges.crowdin.net/boring-notch/localized.svg"></a>
  <img src="https://github.com/TheBoredTeam/boring.notch/actions/workflows/cicd.yml/badge.svg" alt="TheBoringNotch Build & Test" style="margin-right: 10px;" />
  <a href="https://discord.gg/c8JXA7qrPm">
    <img src="https://dcbadge.limes.pink/api/server/https://discord.gg/c8JXA7qrPm?style=flat" alt="Discord Badge" />
  </a>
  <a href="https://www.ko-fi.com/alexander5015">
    <img src="https://srv-cdn.himpfen.io/badges/kofi/kofi-flat.svg" alt="Ko-Fi" />
  </a>
</p>

<p align="center">
  <a href="https://trendshift.io/repositories/14815?utm_source=repository-badge&amp;utm_medium=badge&amp;utm_campaign=badge-repository-14815" target="_blank" rel="noopener noreferrer"><img src="https://trendshift.io/api/badge/repositories/14815" alt="TheBoredTeam%2Fboring.notch |    Trendshift" width="250" height="55"/></a>
</p>
<!--Welcome to **Boring.Notch**, the coolest way to make your MacBook's notch the star of the show! Forget about those boring status bars—our notch turns into a dynamic music control center, complete with a snazzy visualizer and all the music controls you need. It's like having a mini concert right at the top of your screen! -->

Say hello to **Boring Notch**, the coolest way to make your MacBook’s notch the star of the show! Say goodbye to boring status bars: with Boring Notch, your notch transforms into a dynamic music control center, complete with a vibrant visualizer and all the essential music controls you need. But that’s just the start! Boring Notch also offers calendar integration, a handy file shelf with sharing support, a complete MacOS OSD replacement and more!

<p align="center">
  <img src="https://github.com/user-attachments/assets/2d5f69c1-6e7b-4bc2-a6f1-bb9e27cf88a8" alt="Demo GIF" />
</p>

<!--https://github.com/user-attachments/assets/19b87973-4b3a-4853-b532-7e82d1d6b040-->
---
<!--## Table of Contents
- [Installation](#installation)
- [Usage](#usage)
- [Roadmap](#-roadmap)
- [Building from Source](#building-from-source)
- [Contributing](#-contributing)
- [Join our Discord Server](#join-our-discord-server)
- [Star History](#star-history)
- [Buy us a coffee!](#buy-us-a-coffee)
- [Acknowledgments](#-acknowledgments)-->

## Installation

**System Requirements:**
- macOS **14 Sonoma** or later
- Apple Silicon or Intel Mac

---

### Option 1: Download and Install Manually

<a href="https://github.com/TheBoredTeam/boring.notch/releases/latest/download/Boring%20Notch.dmg" target="_self"><img width="200" src="https://github.com/user-attachments/assets/e3179be1-8416-4b8a-b417-743e1ecc67d6" alt="Download for macOS" /></a>

1. Open the downloaded `Boring Notch.dmg` file.
2. Drag **Boring Notch** onto the **Applications** folder in the installer window.
3. Wait for the copy to finish.
4. Eject the Boring Notch disk image in Finder.
5. Open **Boring Notch** from your **Applications** folder.

The installed app stays available after you eject the disk image. Opening the app inside the installer does not install it.

> [!IMPORTANT]
> Release builds are not notarized with Apple (macOS will warn you that Boring Notch is from an unidentified developer on first launch). This is expected behavior.
>
> You'll need to bypass this before the app will open. You only need to do this once. Use one of the methods below.

---

#### Recommended: Terminal (Always Works)

This is the quickest and easiest method. It only requires a single command and works consistently for all users. System Settings can sometimes fail and won't work for non-admin users.

After moving Boring Notch to your Applications folder, run:

```bash
xattr -dr com.apple.quarantine "/Applications/Boring Notch.app"
```

Then open the app normally.

---

#### Alternative: System Settings

> [!NOTE]
> This method doesn't work for all users. If this doesn't work, use the Terminal method above.

1. Try to open the app — you'll see a security warning.
2. Click **OK** to dismiss it.
3. Open **System Settings** > **Privacy & Security**.
4. Scroll to the bottom and click **Open Anyway** next to the Boring Notch warning.
5. Confirm if prompted.

---

### Option 2: Install via Homebrew

You can also install using [Homebrew](https://brew.sh). The Homebrew installation automatically bypasses the macOS security warning described above.

```bash
brew install --cask TheBoredTeam/boring-notch/boring-notch
```

## Usage

- Launch the app, and voilà—your notch is now the coolest part of your screen.
- Hover over the notch to see it expand and reveal all its secrets.
- Use the controls to manage your music like a rockstar.
- Click the star in your menu bar to customize your notch to your heart's content.

## 📋 Roadmap
- [x] Playback live activity 🎧
- [x] Calendar integration 📆
- [x] Reminders integration ☑️
- [x] Mirror 📷
- [x] Charging indicator and current percentage 🔋
- [x] Customizable gesture control 👆🏻
- [x] Shelf functionality with AirDrop 📚
- [x] Notch sizing customization, finetuning on different display sizes 🖥️
- [x] System OSD replacements (volume, brightness, backlight) 🎚️💡⌨️
- [ ] Bluetooth Live Activity (connect/disconnect for bluetooth devices) 
- [ ] Weather integration ⛅️
- [ ] Customizable Layout options 🛠️
- [ ] Lock Screen Widgets 🔒
- [ ] Extension system 🧩
- [ ] Notifications (under consideration) 🔔
<!-- - [ ] Clipboard history manager 📌 `Extension` -->
<!-- - [ ] Download indicator of different browsers (Safari, Chromium browsers, Firefox) 🌍 `Extension`-->
<!-- - [ ] Customizable function buttons 🎛️ -->
<!-- - [ ] App switcher 🪄 -->

<!-- ## 🧩 Extensions
> [!NOTE]
> We’re hard at work on some awesome extensions! Stay tuned, and we’ll keep you updated as soon as they’re released. -->

## Building from Source

### Prerequisites

- **macOS 15.6 or later**
- **Xcode 26 or later**

### Installation

1. **Clone the Repository**:
   ```bash
   git clone https://github.com/TheBoredTeam/boring.notch.git
   cd boring.notch
   ```

2. **Open the Project in Xcode**:
   ```bash
   open boringNotch.xcodeproj
   ```

3. **Build and Run**:
    - Click the "Run" button or press `Cmd + R`. Watch the magic unfold!

### AI Usage

Build and run the app from this branch. For an install that shares neither settings nor update feeds with the official app, build using the Cosmaxis bundle IDs:

```sh
xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Debug \
  -xcconfig AIUsage/Cosmaxis.xcconfig -derivedDataPath .build/cosmaxis build
```

Copy `.build/cosmaxis/Build/Products/Debug/Boring Notch.app` to Applications as `Boring Notch AI Usage.app`. This build does not check the official update feed.

In Terminal, install the pinned Copilot SDK and start the local reader:

```sh
npm ci --ignore-scripts --omit=optional --prefix AIUsage/Tools
swift run --package-path AIUsage boringnotch-usage
```

Use Node.js 22+, Codex CLI, and GitHub Copilot CLI. Sign into the official tools with `codex login` and `/login` inside `copilot`, if needed. The reader uses your existing sessions and does not start agent conversations.

For Devin, sign into the official CLI with `devin auth login`. Start the reader with `--devin-credentials "/absolute/path/to/credentials.toml"` to opt into reading that file. The [default location](https://docs.devin.ai/cli/enterprise/devin-auth#credentials-file-location) is `~/.local/share/devin/credentials.toml`. Devin uses an undocumented quota endpoint; it may not return quota for every plan. Never paste or upload this file.

To keep quota live without leaving Terminal open, stop the foreground reader and install the per-user reader:

```sh
bash AIUsage/Tools/reader-service.sh install --devin-credentials "$HOME/.local/share/devin/credentials.toml"
```

Omit `--devin-credentials` if you don't use Devin. The reader starts now and at login, but only checks providers on request. Run the same command to update it after rebuilding from source; use `bash AIUsage/Tools/reader-service.sh uninstall` to stop it and remove the login item without clearing history or pairing. Use the foreground reader if your provider API keys are exported only in your shell; the login item does not copy them.

The reader detects supported CLIs on `PATH` and checks their existing sign-ins. It does not scan the home directory, browser storage, Keychain, or OMP.

- **Claude Code:** The reader detects sign-in via `claude auth status`. For quota, opt in to the [Claude Code status line](https://code.claude.com/docs/en/statusline#rate-limit-usage). Build the reader with `swift build --package-path AIUsage`, get its directory with `swift build --package-path AIUsage --show-bin-path`, and run the reader executable from your status-line command with `--claude-statusline`. Keep your existing status-line script if you have one; send a copy of its input to the reader. Only Claude Code's reported quota fields are saved. Use an eligible Claude subscription or apps gateway; API-key sessions without a gateway cap do not report this data.
- **OpenRouter:** Set `OPENROUTER_API_KEY` in the reader's environment. The [key API](https://openrouter.ai/docs/api/api-reference/api-keys/get-current-api-key) reports the configured key budget and free-request allowance, not the whole account balance.
- **DeepSeek:** Set `DEEPSEEK_API_KEY` in the reader's environment. The [balance API](https://api-docs.deepseek.com/api/get-user-balance/) reports the available API balance in its original currency.

Open **Settings → AI Usage → Pair Reader** and choose the `Exchange` directory printed by the reader. The **Usage** notch tab shows fresh remaining percentages when available and labels Claude Code data as last-session usage. Select a provider for its last reading, timestamp, and reset times. To open there by default, enable **Settings → Notch → Open AI Usage by default**. Compact mode remains player-only. Boring Notch reads quota snapshots, not credentials, and requests checks at most once a minute while a usage view is open.

In a provider’s details, open **History** for quota trends. Enable **Record quota history** there or in **Settings → AI Usage** to keep up to seven days of readings on this Mac. **Clear Quota History** removes those local samples. The chart fits the checks recorded in the selected range, leaves gaps where no checks ran, and does not infer token counts from quota changes.

**Codex → History → Tokens** uses the signed-in Codex CLI’s [daily usage report](https://learn.chatgpt.com/docs/app-server). Daily totals load on an existing quota check while Tokens is open. No transcript scanning or background polling is added.

Use `--once` before `--devin-credentials` for a one-off quota check without pairing.

Provider artwork is from [Lobe Icons](https://github.com/lobehub/lobe-icons/tree/7b99c6da401e58a966f9f6f3373b000be01b14ba), under the [MIT notice](AIUsage/LobeIcons-LICENSE.txt). Provider marks identify their respective services.

## 🤝 Contributing

We’re all about good vibes and awesome contributions! Read [CONTRIBUTING.md](CONTRIBUTING.md) to learn how you can join the fun!

## Join our Discord Server

<a href="https://discord.gg/GvYcYpAKTu" target="_blank"><img src="https://iili.io/28m3GHv.png" alt="Join The Boring Server!" style="height: 60px !important;width: 217px !important;" ></a>

## Star History
<!-- BROKEN: GitHub now restricts the stargazer API for privacy reasons
<a href="https://www.star-history.com/#TheBoredTeam/boring.notch&Timeline">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline" />
 </picture>
</a>
-->
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-dark.svg">
   <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-light.svg">
   <img src="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-light.svg" alt="TheBoredTeam/boring.notch GitHub star history">
 </picture>

## Support us on Ko-fi!
<!-- <a href="https://www.buymeacoffee.com/jfxh67wvfxq" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-red.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a> -->
<a href="https://www.ko-fi.com/alexander5015" target="_blank"><img src="https://github.com/user-attachments/assets//a76175ef-7e93-475a-8b67-4922ba5964c2" alt="Support us on Ko-fi" style="height: 70px !important;width: 346px !important;" ></a>

## 🎉 Acknowledgments

We would like to express our gratitude to the authors and maintainers of the open-source projects that made this possible. 

## Notable Projects
- **[MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter)** –  An open-source project that allowed us to use the Now Playing source in macOS 15.4+
- **[NotchDrop](https://github.com/Lakr233/NotchDrop)** – An open-source project that has been instrumental in developing the first version of the "Shelf" feature in Boring Notch.

For a full list of licenses and attributions, please see the [Third-Party Licenses](./THIRD_PARTY_LICENSES) file.

### Icon credits: [@maxtron95](https://github.com/maxtron95)
### Website credits: [@himanshhhhuv](https://github.com/himanshhhhuv)

- **SwiftUI**: For making us look like coding wizards.
- **You**: For being awesome and checking out **boring.notch**!

