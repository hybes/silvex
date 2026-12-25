<p align="center"><img src="docs/icon.png" width="112" alt="Silvex icon"></p>

<h1 align="center">Silvex</h1>

**M5 MacBook Air fork.** This branch builds [WinMac 0.1.16](https://github.com/sahib453/WinMac/releases/tag/v0.1.16). The download below is the original release. [Build this branch](#build-silvex) for the tuned launcher. On a 24 GB M5 Air running WinMac 1.3, Automatic uses Smooth 1080 and Fast 2× frame generation. Manual choices take priority.

<p align="center">A native game launcher for Apple Silicon Macs, by <a href="https://github.com/zidhuship">Sidharth S</a></p>

<p align="center">
<a href="https://github.com/zidhuship/silvex/releases/latest/download/Silvex.dmg"><img src="https://img.shields.io/badge/Download-Silvex%201.2.3-4A63F0?style=for-the-badge&logo=apple&logoColor=white" alt="Download Silvex 1.2.2"></a>
</p>

<p align="center"><a href="https://buymeacoffee.com/zidhuxd"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" height="48" alt="Buy me a coffee"></a> 
  <br>
  <a href="https://t.me/+HoHORj9xV2QzY2E9"><img src="https://img.shields.io/badge/Get%20help-Telegram-26A5E4?style=for-the-badge&logo=telegram&logoColor=white" height="48" alt="Get help on Telegram"></a></p>

<p align="center"><a href="#quick-start">Quick start</a> · <a href="#will-it-run-on-my-mac">Compatibility</a> · <a href="#picture-settings">Picture</a> · <a href="#controls">Controls</a> · <a href="#shaders">Shaders</a> · <a href="#troubleshooting">Troubleshooting</a> · <a href="https://github.com/zidhuship/silvex/releases">Releases</a></p>

![The Play page with a game selected and Automatic graphics](docs/play-page.png)

Silvex sets up the [WinMac](https://github.com/sahib453/WinMac) compatibility layer, tunes the picture for your Mac and starts your own game.

- **2x, 3x and 4x frame generation.** Pick how many frames to show for each one the game renders, and a frame rate from 20 to 60.
- **Sharp on the whole screen.** Apple's MetalFX enlarges the game to 1080p, then to every pixel of your display.
- **Steady sound.** The sound gets its own share of the CPU, and a MacBook Air is kept from overheating.
- **The engine is included.** The 51 MB download holds a ready-built WinMac. It installs in about a minute, with a progress bar.
- **Automatic graphics.** Silvex picks the settings for your chip, memory and cooling. Change anything you like, and undo any change with one click.
- **A clear counter in the game.** `Silvex FG - 40` is the frames you really see each second, with CPU and GPU below it. It says `Silvex FPS` when no frames are being made.
- **Room for the game.** Choose which apps to quit before playing. **Select All** applies to desktop apps. You can select menu bar and background apps individually. Silvex remembers your selection, asks before each session and reopens the apps afterwards. Each app controls whether its windows and documents return. You can turn this off in **Graphics → Ask about open apps**.
- **Better water.** Standard, High and Ultra detail, and the game can now read its own river and pool currents.
- **Five presets and a benchmark** that counts rendered frames separately from generated ones.
- **Controller, keyboard and mouse**, with remapping and driving keys.
- **No saves needed.** A new game starts without any. Backups are compared with the originals.
- **Six languages.** English, 简体中文, Русский, العربية, Français and हिन्दी. Choose yours under **Setup → Language**.

> [!IMPORTANT]
> Silvex contains no game files, download links, keys or saves. Use your own copy of the game, and only open programs you trust: Wine can access the files on your Mac.

<a id="set-up"></a>

## Quick start

1. **Install Silvex.** [Download Silvex.dmg](https://github.com/zidhuship/silvex/releases/latest/download/Silvex.dmg), open it and drag **Silvex** onto the **Applications** folder. Then open Silvex from Applications.
2. **Allow it the first time.** Apple has not notarized the app, so macOS may block it. If it does, open **System Settings → Privacy & Security** and choose **Open Anyway**, or [build it yourself](#build-silvex).
3. **Install the engine.** Open **Setup** and work down the list. You need Rosetta and Apple's [Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/). Only Apple may hand out the toolkit, so you sign in there (a free account works), download the `.dmg` and choose it in Silvex. Then click **Install Engine**.
4. **Add your game.** Choose its folder or its main `.exe`. Keep all of the game's files together in that folder.
5. **Let the shaders finish.** The first minutes of a new game are slow while they compile. After that, click **Play**.

![The Setup page with its engine checklist and Install Engine button](docs/setup-page.png)

The included engine needs macOS 26.4 or newer. On an older macOS, Silvex builds the previous engine on your Mac instead: that also needs Apple's Command Line Tools and [Homebrew](https://brew.sh), and takes about an hour. It has 60 Hz frame generation in place of 2x, 3x and 4x.

Prefer to do it by hand? Follow the [manual setup](docs/manual-setup.md).

## Will it run on my Mac?

| | You need |
| --- | --- |
| **Chip** | Any Apple Silicon chip. M3 or newer is a better starting point |
| **Memory** | 16 GB or more |
| **macOS** | 26.4 or newer for the included engine. 15 or newer if Silvex builds it. Frame generation needs 26 |
| **Free space** | 2 GB, or 15 GB if Silvex builds the engine. The game and its shaders are extra |

The gameplay figures below come from a 16 GB M5 MacBook Air. This fork also has [frame generation measurements](docs/performance.md#comparing-smart-and-fast-on-the-m5-air) from a 24 GB M5 Air.

**Your game** must be a compatible Xbox Series build that you are entitled to use, with its `.exe` and data files together. A console purchase alone does not give you one, and archives, installers and PS5 copies do not work. **Setup → Check Setup** checks the engine, the patches and the program file. It cannot promise that a particular build will run.

## Picture settings

| Key | Preset | Render size | Output | Frame generation | Meant for |
| --- | --- | --- | --- | --- | --- |
| 1 | **Native 40** | 768 × 432 | 1080p | Off | Lowest input delay |
| 2 | **Smooth 1080** | 864 × 480 | 1080p | 2x | 16 GB Macs and MacBook Air |
| 3 | **Quality 1080** | 1152 × 656 | 1080p | 2x | Full shadows |
| 4 | **Low Memory** | 768 × 432 | 720p | Off | The lightest picture, for a Mac that struggles |
| 5 | **Detail 1080** | 1264 × 720 | 1080p | 2x | Max and Ultra with 32 GB |

**Automatic** picks one of these for your Mac, and is on for new games. Choosing a preset or moving any control turns it off, and **Automatic** (key 0) turns it back on. A blue arrow beside a control undoes that one change.

**Graphics** also sets the resolution, render scale, sharpness, water, view distance, traffic and crowds. Changes apply the next time you play. The two that matter most for smoothness:

- **Frame rate** is the most frames the game renders each second. **Auto** holds a MacBook Air to 20 in the game world, so heat does not slow it down halfway through. The intro and menus run at 30.
- **Render scale** stops at 66% for 1080p output, or 62% with Ultra water. Larger pictures can exceed the render memory available in the Series S profile used by Silvex.
- **Frame generation** is how many frames you see for each rendered one. 20 rendered at 2x shows up to 40, and at 3x up to 60. 3x and 4x can smear fast motion, and have not been tested in long play.

Also on that page:

- **Graphics → Picture fixes → Ray-traced lighting** uses hardware ray tracing on supported Macs with WinMac 1.3. Try it if characters look sunlit indoors. It can lower the frame rate. Switching it off restores the faster lighting.
- **Picture fixes** also includes steadier thin edges, smoother light and reflections on car glass without blocks. These options start off and can cost frames.
- **How frames are made** chooses the method for generated frames. **Fast** reduces the GPU work on the 24 GB M5 Air in Automatic. Try **Smart** for more detail in smoke or fine wires. Manual presets still use Smart. Before M5, all four use Apple's MetalFX.
- **Screen effects** turns off blur, dark corners and heat haze. **Richer trees and grass** and **Richer light and surfaces** go above the Xbox Series S picture, and cost frames.

![The Graphics page with the preset picker and picture settings](docs/graphics-page.png)

### Measured results

Smooth 1080 with 2x frame generation on a fanless MacBook Air M5 with 16 GB, once it was warm:

| Scene | Rendered FPS | FPS on screen |
| --- | --- | --- |
| Story scenes | About 19.5 | About 39 |
| Open world | 11 to 16 | 22 to 31 |

It is not a steady 60. The game's own work on the CPU is the main limit outdoors. The game uses about 11 GB of memory, so close other large apps on a 16 GB Mac.

Generated frames make motion smoother. They do not make controls faster: those follow the rendered frames, about one frame later. The 40 in Native 40 is a target, and this Mac did not reach it in version 1.0.

[How it works, Terminal options and how to measure](docs/performance.md)

## Controls

Pair a DualSense, DualShock or Xbox controller in macOS, or use the keyboard and mouse:

| Key | On foot | Driving |
| --- | --- | --- |
| W A S D | Move | Gas, steer, brake |
| F | Get in | Get out |
| G | Switch to driving keys | Switch to walking keys |
| H | Driving keys on | |
| Space, Shift | Jump, sprint | |
| Mouse | Look, aim, fire | |
| E, Q, Tab | RB, cover, weapon wheel | E is the horn |
| Fn + F8, F10, F11 | Free the pointer, in-game settings, full screen | |

> [!TIP]
> If W walks when you want to drive, let go of it and tap **G**. In a boat, tap **H** and hold **W**.

On WinMac 1.3, **Controls → Controller → Button prompts** sets the icons shown in the game. Choose **PlayStation** for a DualSense or DualShock. This keeps your existing button mappings. Changes apply on the next launch.

Use **Remap Buttons** to change controller mappings. Older engines use **Remap Buttons and Keys**.

**Full screen** uses macOS's own, and the game runs as an app of its own, called Silvex Game. macOS decides whether to turn on Game Mode for it. That part has not been confirmed yet.

## Shaders

A new game compiles thousands of shaders on its first run, and new places can add more. Expect low FPS and rough sound until that settles.

- **Shaders** shows how many are built, how many are left and about how long that takes.
- **Wait for shaders** shows a small panel until the queue is empty. You can skip it, and compiling continues.
- Finished shaders are kept in `~/Library/Application Support/Silvex/MetalCache`, so later starts are faster. **Back Up** copies them and checks the copy.

## Saves and your files

- You do not need any saves to play. The game makes its first one as you play.
- **Setup → Saves → Back Up** copies your saves to a new dated folder. Silvex can also do it before each game. Quit the game before you back up.
- Saves are in `~/Library/Application Support/Silvex/Saves`. The first time you play after updating from 1.0, Silvex copies your saves there and leaves the originals in `Engines/WinMac-1.2`. Keep that folder until you have loaded a save.
- The picture on the Play page is a frame from your last session. It stays on your Mac, and you can turn it off in **Graphics**.
- Removing a game from Silvex leaves its files alone.

## Troubleshooting

| Problem | Try this |
| --- | --- |
| **Lag or broken sound** | Wait until the shader queue is clear, then choose Smooth 1080 |
| **"There are no saves in this folder"** | Update to 1.2. Versions before it stopped here when a backup before play was on and there was nothing to copy yet |
| **Swimmers, boats or cars drift to one side in water** | Open **Setup** and choose **Update Engine** |
| **Lower FPS than in 1.1** | Update to 1.2.2. Version 1.2 turned on picture fixes that cost frames. They are off now, under **Graphics → Picture fixes** |
| **The game quits, or the Mac swaps** | Close your browser and other large apps, then try Low Memory |
| **"Not all patches are applied"** | The message names the ones still to apply. See [manual setup](docs/manual-setup.md) |
| **Controls feel late** | Choose Native 40. Generated frames add delay |
| **Black screen** | See whether the count on the Shaders page changes. If it does not, quit the game and use **Setup → Check Setup** |
| **Trails behind moving things** | Turn off frame generation in Graphics |
| **Presets change nothing** | Press Fn + F10 in the game and set its upscaler, frame generation and scaling to Default |
| **"Silvex can't be opened"** | Version 1.0 could fail like this after installing itself. Download the newest version and drag it to Applications |
| **Setup stopped** | Open **Setup**, finish any step without a tick, then click the button again. Your saves stay in place |
| **"WinMac source changed"** | Setup never overwrites your edits. Move the engine folder aside, keep it for its saves, and set up again |
| **The game is not accepted**, "is not the game itself" or "too small in memory" | You chose a launcher or an installer. Choose the large `.exe` in the same folder as the `.rpf` files. From 1.2.2 on you can also choose the whole game folder, and Silvex finds it |

Still stuck? [Report a problem](https://github.com/zidhuship/silvex/issues) with your Mac, macOS version, preset and scene. Do not attach game files or saves.

## Set up with an AI assistant

A coding assistant with access to Terminal can do the manual setup with you. Paste this:

```text
Help me set up Silvex and WinMac on my Apple Silicon Mac. Follow
https://github.com/zidhuship/silvex/blob/main/docs/manual-setup.md

I have my own game files. Do not download, upload, move or change them, and
leave my saves and any existing WinMac folder alone.

First check my Mac, free space and required tools. If I need Apple's Game
Porting Toolkit, show me Apple's page and let me sign in myself. Use two new
folders side by side, the WinMac commit named in the guide, and every patch in
the guide's order. Show me setup.sh before you run it.

Run each check in the guide, tell me what passed, and explain any error in
plain words. Leave starting the game to me.
```

## Build Silvex

You need an Apple Silicon Mac with Apple's Command Line Tools (`xcode-select --install`).

```bash
git clone --branch performance/m5-air https://github.com/hybes/silvex.git
```

Mount the original [Silvex 1.2.3 disk image](https://github.com/zidhuship/silvex/releases/tag/v1.2.3). The build checks the WinMac 1.3-6 archive, imports the pinned 0.1.16 changes and compiles the Windows runtime, native shader compiler and Metal bridges. Only a 24 GB M5 MacBook Air selects the Air bridge. Install Rust via rustup, the Windows GNU LLVM target, Homebrew LLVM and MinGW-w64. You still need Apple's Game Porting Toolkit for setup.

```bash
cd silvex
stock="/Volumes/Silvex/Silvex.app/Contents/Resources"
rustup target add x86_64-pc-windows-gnullvm
python3 Silvex/Engine/Air/build.py "$stock/Engine.tar.xz" Silvex/build/air-engine
ENGINE_DIR="$PWD/Silvex/build/air-engine" ./Silvex/build.sh --dmg
```

Use a new output directory for each engine build. Add `--test` to the Python command to run the heap, Metal and shader checks on the Air. The tests also need Rosetta. Pass `--winmac /path/to/WinMac` to use a checkout that contains the release commit. The build prints the path to the app and its disk image. Set `ENGINE_DIR="$stock"` to keep the original engine. Omit `ENGINE_DIR` for a launcher that builds the older WinMac engine locally.

## Verify or remove the patches

```bash
./silvex/Silvex/Tests/check.sh
```

```bash
WINMAC_ROOT=/path/to/WinMac-16GB ./silvex/check.sh
```

The first tests the app. The second applies every patch to a temporary copy of WinMac. Neither starts a game. To undo the patches in your own WinMac folder, see [Return to stock WinMac](docs/manual-setup.md#return-to-stock-winmac).

## Credits and license

Silvex is made by [Sidharth S](https://github.com/zidhuship) and released under [GPL-3.0-or-later](LICENSE), without warranty.

It runs games through [WinMac](https://github.com/sahib453/WinMac) by its contributors. [NOTICE](NOTICE) lists what came from whom. The source code of the included engine is on the [release page](https://github.com/zidhuship/silvex/releases/latest).

Silvex is an independent project. It is not affiliated with or endorsed by any game developer, publisher or platform holder. Trademarks belong to their owners.

<p align="center"><a href="https://buymeacoffee.com/zidhuxd"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" height="48" alt="Buy me a coffee"></a> <a href="https://t.me/+HoHORj9xV2QzY2E9"><img src="https://img.shields.io/badge/Get%20help-Telegram-26A5E4?style=for-the-badge&logo=telegram&logoColor=white" height="48" alt="Get help on Telegram"></a></p>

<p align="center"><a href="https://zidhuxd.com">zidhuxd.com</a></p>
