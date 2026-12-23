# Escape Velocity Override on Kestrel

A port of *Escape Velocity: Override* (Ambrosia Software, 1998) from the classic Mac OS to today's computers. It plays the original game's own data on the open-source [Kestrel](https://github.com/Evocation-Games/KestrelEngine) engine.

- **Windows**, **Linux** (with the Steam Deck in mind) and **macOS** (Apple Silicon)
- The original rules, or the same game with its bugs fixed
- HD pictures you can turn on in the preferences
- Classic plug-ins, difficulty levels, and mouse, keyboard or controller

Pilots are saved beside the game, in its `Saves` folder. On Linux they are in `~/.local/share/EVOverride`.

## Download

Ready-made copies are under this repository's **Releases**.

## Build it yourself

You need an internet connection the first time, because the build downloads the Kestrel engine. The finished game is put in `build/package`.

### Windows

1. Install [Git](https://git-scm.com) and [MSYS2](https://www.msys2.org). Leave MSYS2 in `C:\msys64`, or put its folder's path in an environment variable called `EVO_MSYS2`.
2. Install the compilers. In PowerShell:

   ```powershell
   C:\msys64\usr\bin\bash.exe -lc "pacman -S --needed --noconfirm mingw-w64-x86_64-{clang,gcc,cmake,ninja,make,freetype,openal,glew,libpng,zlib,bzip2,python}"
   ```

3. Clone this repository, open PowerShell in its folder and run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File build.ps1
   ```

4. Open `build\package\EV Override\Play EV Override.cmd`.

### Linux

These are the packages for Ubuntu or Debian. The game runs on systems at least as new as the one it was built on, so build on Ubuntu 22.04 if you want to share the result or play on a Steam Deck.

```bash
sudo apt-get install -y git curl file python3 build-essential clang cmake ninja-build libglew-dev libglfw3-dev libopenal-dev libgl1-mesa-dev libfreetype-dev libpng-dev libbz2-dev libfontconfig-dev zlib1g-dev libclang-dev libxrandr-dev libxinerama-dev libxcursor-dev libxi-dev libxkbcommon-dev libwayland-dev wayland-protocols
```

```bash
bash build.sh
```

The build ends by starting the game briefly to check it, so run it from a desktop session. The result is an AppImage: one file that you make executable and open.

### macOS

Only Macs with Apple Silicon are supported. Install the Command Line Tools (`xcode-select --install`) and [Homebrew](https://brew.sh), then:

```bash
brew install cmake ninja llvm@15
```

```bash
bash build.sh
```

The app isn't registered with Apple, so macOS stops it the first time. The Read Me beside the app says how to open it.

### Options

| Windows | Linux and macOS | |
| --- | --- | --- |
| `-NoHD` | `--no-hd` | Leaves out the HD pictures |
| `-Test` | `--test` | Also runs the engine's own tests |

### Updating

Run `git pull`, then build again. If the build says that the engine has changed, delete the `KestrelEngine` folder first.

## Plug-ins

Click **Mods** on the Main Screen (or press M) and choose **Open Mods Folder**. Put classic Override plug-ins (`.rsrc` files) there, start the game again, and switch them on there. Plug-ins that interfere with each other can't be on together. Third-party plug-ins belong to their authors and aren't in this repository.

## What is here

| Path | Contents |
| --- | --- |
| `build.ps1`, `build.sh` | The whole build in one step |
| `build-kestrel*` | Compile the engine |
| `engine-patches` | The Kestrel version this port uses, and its changes to it |
| `override` | The game's code, fonts and packaging |
| `resource-compatibility/gameplay-data` | The game's rules |
| `game-data` | The original game's resource files, unchanged, and a description of their record layouts |
| `upscale` | The HD pictures |

The `*_check.lua` files are the port's automatic tests. They are compiled into the game, but do nothing when you play.

## Credits and licences

- *Escape Velocity: Override* was published by Ambrosia Software in 1998. The original data in `game-data`, and the HD pictures made from its artwork, belong to their owners and are **not** covered by this repository's MIT licence.
- [Kestrel](https://github.com/Evocation-Games/KestrelEngine) is by Tom Hancocks, under the MIT licence.
- The port's own code is under the [MIT licence](LICENSE).
- The fonts are under the SIL Open Font License: see `override/fonts`.
- Other software in the game: [THIRD-PARTY-NOTICES.txt](override/licences/THIRD-PARTY-NOTICES.txt).
