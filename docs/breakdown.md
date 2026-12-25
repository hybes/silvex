# What is inside Silvex

In December 2026, security writers looked at Silvex and asked fair questions about the download. This page goes through what they found, says where they are right, and shows how to check each point yourself.

## The short version

- Silvex has no password prompt, no background service, no analytics and no game files.
- The launcher has no code that connects to the internet. Its links open in your browser when you click them.
- Apple has **not** notarized Silvex. The warning macOS shows is correct, not a mistake.
- The fake game download in the news is a different thing, from a different website. Only download Silvex from [this project's releases](https://github.com/zidhuship/silvex/releases).

## What Gridinsoft reported

Gridinsoft tested version 1.2.3 without an internet connection and published an article on December 25, 2026.

| They found | What it means |
| --- | --- |
| The disk image is mostly one file, `Engine.tar.xz` | True. That is the engine that runs your game, packed so the download stays near 50 MB. [What is in it](#the-engine-file) |
| No copy of the game inside | True. You bring your own |
| An ad hoc signature, with no Apple Team ID | True. An ad hoc signature shows whether a file inside the app was changed. It does **not** prove who made it |
| Not notarized, so macOS blocks the first start | True. Notarization needs a paid Apple developer account, which this project does not have |
| Text about Downloads, Documents and Desktop in the app's settings | macOS shows that text when an app opens a file in one of those folders. Silvex needs it because that is where most people keep their game. It does not search those folders |
| No password prompt, no Full Disk Access request, nothing added to LaunchAgents or LaunchDaemons | True, and still so in 2.0 |
| A renamed text file was refused as a game | True. Silvex checks the header of the program you choose |
| They could not say what Silvex does online | A fair limit of an offline test. [The answer is below](#does-it-send-anything) |
| A program run through Wine can reach files on your Mac | True, and the most important point on this page. [More below](#the-real-risk) |

The article also asks about WhaleRAT, a separate Android project. Nothing from it is in Silvex, and Gridinsoft found no sign of it either.

WindowsForum ran a story on the same two subjects: the missing notarization, and the separate fake download.

## The fake download

Gridinsoft describes a scam page that pretended to offer the game for Mac and installed software that steals data. It says that page is unrelated to Silvex and was reported five days before this repository appeared.

How to tell the difference:

- Silvex comes only from `github.com/zidhuship/silvex`.
- Silvex never offers you the game.
- To install it, you drag an app to Applications. **No step of the normal setup asks for your Mac password or tells you to paste a command from a website into Terminal.** The one exception is Rosetta: Silvex can copy Apple's own command, `softwareupdate --install-rosetta`, if your Mac does not have it yet.

If you ran something from another site, that is not Silvex, and removing Silvex will not help. Disconnect that Mac, change your passwords from another device, and get help from someone you trust.

## The engine file

`Engine.tar.xz` holds a Windows compatibility layer and its graphics bridge, built from open source projects. [NOTICE](../NOTICE) names every one of them with its license. The source of each engine version is on the [releases page](https://github.com/zidhuship/silvex/releases).

Silvex compares the file with the checksum in `Engine.txt`, then unpacks it to `~/Library/Application Support/Silvex/Engines`. Apple's Game Porting Toolkit is not included, because only Apple may hand it out.

You can list what is in it without running anything:

```bash
tar -tJf /Applications/Silvex.app/Contents/Resources/Engine.tar.xz | less
```

## Does it send anything

- **The launcher:** no. It does not use Apple's networking frameworks, and it does not check for updates by itself.
- **The game:** the engine answers a game's Windows network calls as if the network cable were unplugged. Only connections inside your own Mac work.
- **On macOS 15 to 26.3:** the ready-built engine needs macOS 26.4, so there Silvex downloads source code and build tools to build an older one. It asks before it starts.

To watch it yourself, use a firewall app such as LuLu or Little Snitch, or run this while Silvex is open. No output means no connections:

```bash
lsof -nP -i -a -p "$(pgrep -x Silvex)"
```

## The real risk

Silvex runs a Windows program that **you** choose, and that program can read and change files your account can reach. The network block is made for games. It is not a security wall against a harmful program.

So the question is less "is Silvex safe" than "where did this game copy come from". Use only your own copy of a game you are entitled to. If somebody sends you Silvex and a game together, do not run it.

## Check your download

Each release lists its checksums in `SHA256SUMS.txt`. Compare them with your file:

```bash
shasum -a 256 ~/Downloads/Silvex.dmg
```

See how the app is signed:

```bash
codesign -dv --verbose=2 /Applications/Silvex.app
```

If you would rather not trust a ready-made app, [build it yourself](../README.md#build-silvex). If you do not want to go past Apple's warning, that is a sensible choice too.

## Remove everything

Quit Silvex, then delete the app from Applications and this folder. **Your saves are inside it**, so copy `Saves` first if you want to keep them:

```text
~/Library/Application Support/Silvex
```

Found something that looks wrong? Please [open an issue](https://github.com/zidhuship/silvex/issues).
