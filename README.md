<div align="center">

<img src="docs/media/panel.png" alt="The HashNotch panel open below the notch on a MacBook: internet speed with a graph, how much data has gone through today and which programs used it, battery with time remaining, AI tokens counted today, processor, drive and battery temperatures, memory, CPU, a timer set with a wheel, and how full the disk is." width="100%">

<sub>The panel above is a real screenshot, placed on a picture of a MacBook. Everything on screen other than HashNotch itself — the wallpaper, the Dock and its icons, the menu bar, and the Mac — belongs to Apple Inc. and appears only to show where the app sits. HashNotch is an independent project: it is not affiliated with, endorsed by, or sponsored by Apple, and Apple, macOS, MacBook and the Apple logo are trademarks of Apple Inc. “Claude” appears in the by-app list because a program of that name used data on the day this was taken — Claude is a trademark of Anthropic PBC, and naming it is a readout of what your own Mac reports rather than an endorsement or a partnership by either side. The figures are one Mac at one moment; yours will show its own.</sub>

<img src="Packaging/AppIcon-master.png" width="104" alt="HashNotch">

# HashNotch

### The MacBook notch, made useful. Nothing about you leaves your Mac.

Your music, your Mac's vital signs, your AI tools' notices and who has your microphone,<br>
one glance at the notch away. No account, no telemetry, no servers.

**See the unseen.**

<a href="https://github.com/Hash-7777/HashNotch/releases/latest"><img alt="Download" src="https://img.shields.io/badge/Download-238636?style=flat-square&logo=apple&logoColor=ffffff"></a>
<a href="https://youtu.be/SikkYufPbD4"><img alt="Watch the HashNotch film" src="https://img.shields.io/badge/Watch%20the%20film-373e47?style=flat-square&logo=youtube&logoColor=e8eaed"></a>
<a href="CHANGELOG.md"><img alt="Release notes" src="https://img.shields.io/badge/Release%20notes-373e47?style=flat-square&logo=github&logoColor=e8eaed"></a>
<a href="SECURITY.md"><img alt="Security and privacy" src="https://img.shields.io/badge/Security%20%26%20privacy-373e47?style=flat-square&logo=github&logoColor=e8eaed"></a>

<a href="https://github.com/Hash-7777/HashNotch/actions/workflows/build.yml"><img alt="Build and check" src="https://github.com/Hash-7777/HashNotch/actions/workflows/build.yml/badge.svg"></a>
<img alt="GNU General Public License v3" src="https://img.shields.io/badge/GPL%20v3-2d333b?style=flat-square">
<img alt="macOS 12 and later on Apple Silicon" src="https://img.shields.io/badge/macOS%2012%2B%20Apple%20Silicon-2d333b?style=flat-square&logo=apple&logoColor=c9d1d9">
<img alt="Native Swift" src="https://img.shields.io/badge/Native%20Swift-2d333b?style=flat-square&logo=swift&logoColor=c9d1d9">
<img alt="Version 1.7.5" src="https://img.shields.io/badge/v1.7.5-2d333b?style=flat-square">
<img alt="1376 automated checks passing" src="https://img.shields.io/badge/checks-1376%20passing-2d333b?style=flat-square">
<a href="https://github.com/Hash-7777/HashNotch/releases"><img alt="Total downloads" src="https://img.shields.io/github/downloads/Hash-7777/HashNotch/total?style=flat-square&label=downloads&color=2d333b&labelColor=2d333b&logo=github&logoColor=c9d1d9"></a>

</div>

<br>

<table>
<tr><td width="28%" valign="top"><b>Nothing phones home</b></td><td valign="top">No analytics, no crash reports, no update checks. The one network request is a cover for what is playing, from two image hosts, each with its own switch. <a href="SECURITY.md">SECURITY.md</a> lists everything it reads.</td></tr>
<tr><td width="28%" valign="top"><b>Asks before it reads</b></td><td valign="top">On a new install nothing runs until you accept a window that names what every indicator reads. Refuse, and it quits and takes its settings with it.</td></tr>
<tr><td width="28%" valign="top"><b>Every player, no list</b></td><td valign="top">macOS itself is asked what is playing, so any app that plays shows up, including one released next year.</td></tr>
<tr><td width="28%" valign="top"><b>Off means off</b></td><td valign="top">An indicator switched off stops reading, not just showing. With the Mac locked, the island and every indicator stop.</td></tr>
<tr><td width="28%" valign="top"><b>Readable to the last line</b></td><td valign="top">GPL v3. Native Swift, seventeen indicators each in its own module, 1376 automated checks on every change, every commit signed.</td></tr>
</table>

> **Version 1.7.5, calmer and clearer.** Paused music steps aside after 20 seconds, a chat sound in a web page no longer sticks as a song, the microphone and camera show as round badges in the colours macOS uses, and more of your local AI apps reach the notch. [What is new](https://github.com/Hash-7777/HashNotch/releases/tag/v1.7.5).

## See it run

<table>
<tr>
<td width="50%" valign="top">
<a href="https://youtu.be/SikkYufPbD4"><img src="docs/media/film.jpg" alt="Play the HashNotch film on YouTube: the name HashNotch above the line Free and open source" width="100%"></a>
</td>
<td width="50%" valign="top">
<b><a href="https://youtu.be/SikkYufPbD4">HashNotch, the notch made useful</a></b> &middot; 0:52
<br><br>
Your music, your Mac's vital signs and its notices in the MacBook notch, recorded from the app itself with made-up figures.
</td>
</tr>
</table>

## How it works

<div align="center">
<img src="docs/media/states.svg" alt="Three states: at rest the island is just the notch; when something is live a slim strip appears beside it; hovering the notch drops the full panel below the menu bar." width="100%">
</div>

Three states, and it is only ever in one of them. **At rest it is invisible** — a black shape exactly the size of your notch. **When something is happening** a slim strip appears beside it without you doing anything. **Hover the notch** and the whole panel drops down, below the menu bar, so it never covers your menus.

Swipe **down** on the notch to open it. Swipe **sideways** across the open panel to change track.

## What it shows

<table>
<tr><td width="22%" valign="top"><b>Now playing</b></td><td valign="top">anything that plays: Spotify, Apple Music, TV, Podcasts, Anghami, VLC, a browser tab. Title, artist, live position, a progress bar you can drag, and a volume slider. Album art comes from Spotify and Apple Music, and a video's thumbnail from your browser; anything else shows a placeholder tile. A paused track steps aside after 20 seconds and comes back when it plays; set the wait, or keep it, under Settings → General → Music.</td></tr>
<tr><td width="22%" valign="top"><b>Focus</b></td><td valign="top">a stretch of work, a short rest, a longer one every few rounds, counted down in the notch with the edge lit while you are meant to be working, and paused whenever you need it to be. Underneath it, one sentence: <i>You focused 9 hr 20 min in the last 7 days.</i><br><br>It knows when your screen went away, so <b>a stretch you walked out of without pausing it ends when you left and never counts as finished</b> — most timers of this kind are self-reported guesses. It keeps a week so the sentence has something to add up: a date and two numbers a day, never what you were working on. Delete it any time in Settings. Nothing about your day is ever sent anywhere.</td></tr>
<tr><td width="22%" valign="top"><b>While you were away</b></td><td valign="top">shut the lid, come back, and the island says what you missed in one line: how long you were gone, how much data went through, whether the battery fell, what an agent spent. It is the only readout here about the past, and it <b>reads nothing of its own</b> — every number in it was already being kept by one of the indicators above, and this subtracts two moments of them. Only indicators that can honestly answer across an absence take part: nothing is watched while the screen is away, so anything that had to keep watching to know is left out rather than guessed at.</td></tr>
<tr><td width="22%" valign="top"><b>Microphone and camera</b></td><td valign="top">the moment any app opens your microphone or a camera, a round badge (orange for the microphone, green for a camera) and a running timer appear beside the notch, with that app's own icon: FaceTime, Zoom, Teams, a browser call, a voice memo. One row, not two, so a video call reads as one thing — and the strip shows a microphone, a camera, or both, so a glance says which. It asks macOS one yes-or-no question per app — <i>does this app have an input stream open</i> — and one per camera — <i>is this camera running</i> — and <b>never listens, watches, records or transcribes</b>. It holds no microphone or camera permission of its own, and could not use one.<br><br>A camera cannot be traced to an app: macOS publishes no list of which process is using one, so a camera on its own is shown as live and named as nothing rather than blamed on a likely guess. And this says an app <b>holds</b> your microphone, which is not the same as you being heard — plenty of apps, Google Meet among them, keep it open and mute in software.</td></tr>
<tr><td width="22%" valign="top"><b>Internet</b></td><td valign="top">live upload and download, with the last half-minute graphed underneath, and how much has gone through: today, this month, or since you last reset it. Underneath that, a breakdown you can open: one bar for the whole span, cut into the three apps that used the most, with each one's icon, name, amount and share. A browser's helpers count as the browser, and macOS's own services are named for what they do. What one app sent and received separately is one hover away. Shut, it still names the biggest. Everything else has a row of its own, which includes whatever went through while HashNotch was closed: your Mac keeps no per-program history, because those counters live inside the programs themselves and go when they do. The total above has no such limit. Your choice of span under Settings → General, and the breakdown has its own switch there.</td></tr>
<tr><td width="22%" valign="top"><b>Battery</b></td><td valign="top">a real battery filled to the level it is actually at, the way the one in your menu bar is, with time left, time to full, adapter wattage and Low Power Mode. Capped at 80% for its health? It counts down to <i>that</i>, not to a full charge it will never reach.</td></tr>
<tr><td width="22%" valign="top"><b>Power consumption</b></td><td valign="top">how many watts the whole Mac is using right now, on battery or on the charger. On the charger it turns red at 90% of what the charger can give — the point where the battery starts helping out even though you are plugged in.</td></tr>
<tr><td width="22%" valign="top"><b>Processor and memory</b></td><td valign="top">how hard your Mac is working, in the same figures Activity Monitor shows.</td></tr>
<tr><td width="22%" valign="top"><b>Graphics</b></td><td valign="top">how busy the graphics processor is, as a number and a graph beside the processor's, read from the graphics driver's own figure.</td></tr>
<tr><td width="22%" valign="top"><b>In the menu bar</b></td><td valign="top">small live figures for the processor, graphics, memory and temperature, a word above each number, all in one compact item beside the clock. Click it for a glass panel with the same figures larger and the choices: which figures, and how often they refresh, every two seconds unless you pick another. Processor, memory and temperature are there from the start; switch any off, or GPU on. With none switched on, nothing is read for it. On a notched MacBook with a crowded menu bar, macOS hides the items that do not fit beside the notch — this one included — which is why it takes one compact place rather than four.</td></tr>
<tr><td width="22%" valign="top"><b>Temperatures</b></td><td valign="top">the real sensors inside your Mac, not an estimate. On Apple Silicon it reads the on-die sensors; on every other Mac it reads the System Management Controller, so an Intel MacBook gets real readings too.</td></tr>
<tr><td width="22%" valign="top"><b>AI tokens</b></td><td valign="top">what you have spent today, across Claude Code, HashCortX, HashCerebrum, Hash LMG and any app that publishes a daily snapshot on this Mac. Counted once an hour unless you choose otherwise, from every ten seconds to once every two hours, whether or not the panel is open, and the panel's refresh button counts at once.</td></tr>
<tr><td width="22%" valign="top"><b>Storage</b></td><td valign="top">how full the disk is, using the figure <code>df</code> and Disk Utility agree on.</td></tr>
<tr><td width="22%" valign="top"><b>And more</b></td><td valign="top"><b>Timer</b>, <b>downloads</b>, <b>AirPods charge</b>, and <b>live activities</b> anything can post to.</td></tr>
</table>

Switch any of them off, drag to reorder, restyle each one. The panel is yours — and if you go too far, one button puts the look back, and another puts everything back.

## Why this one

**Every app is read, not a list of supported ones.** There is no hand-written support per player: macOS itself is asked what is playing, so a niche music app, a podcast player or something released next year shows its title, artist and position on day one, with no update from me.

**One kind of network request, and only that one.** Fetching a cover — from Spotify's own image servers or YouTube's thumbnail host, over HTTPS, size-capped, refused if a redirect would leave them. Each is a separate switch in Settings, so you can allow the one you use and refuse the other, or refuse both and the app makes no network requests at all. Nothing else in the app touches the network, and nothing about you is ever sent anywhere. You can watch it with Little Snitch in about ten seconds.

**Nothing while your Mac is locked.** The island leaves the screen the moment you lock it, and every indicator stops with it — not dimmed, not covered, gone. What the notch shows is a summary of your afternoon, and a locked Mac is exactly when somebody who is not you might be standing in front of it.

**Nothing runs until you have been asked, and you can say no.** On first launch the app has read nothing. A window lists what every indicator reads, and what it will never do, and not one of them starts until you accept — until then the app is in the same state as having everything switched off, not merely promising to be. Refusing quits and takes the settings file with it, so saying no leaves your Mac as it was.

**Off means off.** Switching an indicator off stops it *reading*, not just showing. A feature that is off opens no files, runs no subprocess, and can trigger none of the permission prompts.

**One glance, then gone.** Something that just happened outranks something merely still true. A finished job takes the strip for a few seconds and hands it back to the music.

**Verified, not asserted.** 1376 automated checks run before every push — the parsers, the geometry, the privacy rules, and the arithmetic behind every readout. Every commit is signed.

```
$ swift run HashNotchChecks
  ok   a feature that is off is never started
  ok   the optimistic "could be made free" figure is not used as free space
  ok   a cover that arrives after a skip is dropped
  ok   an app outside the standard folders is refused
  ok   the checks create no preference domains at all
  ...
All checks passed.
```

## Install

1. Download the disk image — `HashNotch-1.7.5.dmg` — from [Releases](https://github.com/Hash-7777/HashNotch/releases/latest) and open it. Drag **HashNotch** onto the **Applications** folder shown beside it, then eject the disk image.
2. First launch, macOS says it cannot verify the developer. Click **Done**, then open **System Settings → Privacy & Security**, scroll to the bottom, and click **Open Anyway**. Once only.
3. **Hover the notch.** No Dock icon — the notch is the whole interface, with small live figures beside the clock. The gear beside the notch opens settings.

### Upgrading from Hash D Island

**Drag the old `Hash D Island` app to the Trash.** Installing this one does not replace it — the two have different names, so both sit in Applications, and macOS remembers "open at login" against the *old* one. Leave it there and every restart quietly launches the old app instead of this one, which looks exactly like the new app losing all its settings: the panel comes back with nothing you chose, and the permission questions are asked again. They are not lost. The old app keeps its own separate settings, and you are looking at those.

Then open **System Settings → General → Login Items** and remove any leftover **Hash D Island** entry with the **−** button. Deleting the app does not remove that entry on its own.

Everything you set up carries over to this app the first time you open it, and the notch keeps reading the old activities folder until you re-run the Claude Code installer.

### If the app still will not open

Sometimes there is no **Open Anyway** button to click, or clicking it changes nothing. That is not a broken download. When a file arrives from the internet macOS attaches a hidden "quarantine" label to it, and for an app without a paid Apple certificate macOS will sometimes refuse it outright rather than offer you the choice.

One command removes that label:

```bash
xattr -dr com.apple.quarantine "/Applications/HashNotch.app"
```

Open **Terminal** (press ⌘Space, type `Terminal`, press Return), paste that line, press Return. It prints nothing — that means it worked. Now open the app normally.

Run it **after** the app is already in Applications. If you drag the app somewhere else afterwards, you do not need to run it again.

**What that command actually does,** because you should never paste something into a terminal on trust alone: `xattr` reads and edits the hidden labels macOS attaches to files. `com.apple.quarantine` is the one meaning "this was downloaded". The `-d` deletes that one label and `-r` applies it through the app's folder. It touches nothing else on your Mac, needs no password, and affects only this one app. You can see the label before removing it with `xattr "/Applications/HashNotch.app"`.

### Which macOS

<div align="center">
<img src="docs/media/support.svg" alt="Supported macOS releases: macOS 27 built and verified, Tahoe 26 and Sequoia 15 fully supported and checked on every change, Sonoma 14 and Ventura 13 fully supported, Monterey 12 supported except Open at Login, Big Sur 11 not supported." width="100%">
</div>

On **Monterey**, everything works except Open at Login, which needs macOS 13 — and the app says so plainly rather than failing quietly. **Big Sur** is out: some of the drawing this relies on does not exist there.

Any **Apple Silicon** Mac (M1 and later). Every macOS release gets every feature; the older ones simply do without a little polish the newer ones added — live numbers cross-fade instead of rolling like an odometer, and the settings scrollbar shows in the system's usual way. Nothing is missing, and nothing is slower.

> **Why the extra step?** It reads system-wide Now Playing and the real temperature sensors, which need Apple interfaces the App Store does not allow — so it ships straight from here. Everything it reads is spelled out in **[SECURITY.md](SECURITY.md)**.

**No notch?** It still works. The island is drawn against the top bezel and made exactly as tall as your menu bar, so it fills the one part macOS never uses — the middle, between the app menus on the left and the status icons on the right. Nudge its position and size per display in Settings.

## Privacy, permissions and terms

No accounts. No analytics. No telemetry. No servers. The app writes no files — its only stored state is its own settings.

### Nothing runs until you have been asked

On a new install, HashNotch has read nothing. Before a single indicator starts, a window names what each one reads and what it will never do, and **nothing begins until you accept**.

That is stricter than a notice with an OK button. Until you answer, every feature is stopped rather than started, so the app is in the same state as having everything switched off — no file is opened, no command is run, and none of the requests below can even be triggered.

**And there are two answers, not one.** *Refuse and quit* closes the app and removes its settings file, so a Mac that said no is left exactly as it was found. Open it again and it asks again. A window that offers a single button is not asking permission; it is standing in the doorway.

Once it is running, every indicator can be switched off — and switching one off stops it reading, not just showing.

### Every permission macOS may show you

Each one, when it appears, and — the question usually left out — **what you lose by refusing**.

| Permission | When you're asked | What for | If you refuse |
| --- | --- | --- | --- |
| **Control Spotify / Apple Music** | First time you press play, pause or skip on one of their tracks | Once either app is paused it hands back the system's media session, and only its own controls can restart it | Those buttons stop working *for those two apps*. Every other player is unaffected |
| **Control your browser** | Only on older systems, and only if a web video is playing with no picture found yet | To read the playing tab's address so its thumbnail can be shown. The tab list never leaves the helper — only the one picture address returns | A web video shows a plain tile instead of a thumbnail |
| **Your Downloads folder** | First time the download notice looks there | To read *file names*, so the notch can say when a download finishes | No download notice. Everything else is unaffected — or switch Downloads off and it never looks |
| **Notifications** | First time you start a timer | To post a banner when the timer ends | The timer still chimes and still shows "Time's up" at the notch |
| **Accessibility** | **Only if you switch on "Control video in your browser" yourself.** Off until you do | Pressing the keyboard's play/next/previous keys is the only way to reach a browser video, and macOS gates those three keys behind this | Media buttons still work for Spotify and Apple Music |

### What it never asks for

**Screen Recording**, **Input Monitoring** and **Full Disk Access** are never requested under any setting. If macOS ever shows you one of these in this app's name, something is wrong — don't grant it.

It also **holds no microphone permission and could not use one.** The microphone indicator asks macOS a yes-or-no question — *does this app have an input stream open* — and nothing is ever listened to, recorded or transcribed.

### The one network request

Fetching the cover for what's playing: HTTPS only, restricted to the image servers of the two services that can be reached at all — **Spotify and YouTube** — size-capped, and refused if a redirect would lead elsewhere. Each is its own switch under **Settings → General → Cover art**; turn one off and its host is refused by the downloader itself, not merely hidden, and with both off the app makes no network requests at all. It uses a throwaway session, so not even an image cache lands on disk. **Nothing else in the app touches the network**, and nothing about you is ever sent anywhere. Watch it with Little Snitch in about ten seconds.

### Terms

HashNotch is free software under the **[GNU General Public License v3](LICENSE)** or later. Use it for anything, read all of it, change it, pass it on — anything you distribute built on it stays free too, with its source available.

It comes with **no warranty of any kind**, and you run it at your own risk; the author is not liable for any loss or damage arising from its use (sections 15 and 16 of the licence). The readings are for information only — **don't rely on them where being wrong would be dangerous or costly.**

There is no account, no server and no collection, so there is nothing for anyone to hand over, sell, lose, or be compelled to produce. That is a property of how it is built rather than a promise about behaviour, and you can confirm it by reading the source.

Apple, Spotify, YouTube and every other product named here belong to their owners, are named only to say what works with what, and none of them endorse or are connected with this app.

### Removing it

Four steps, and this is every trace: switch **Open at Login** off and quit; drag the app to the Trash; delete `~/.hashnotch`; run `defaults delete com.hashnotch.app`. No launch agents, no caches, no receipts. If you ever ran it under its former name, add `~/.hashdisland` and `defaults delete com.hashdisland.app` — this app still reads both, so they are part of the list.

Every value it reads, both private Apple interfaces it uses, and the full detail: **[SECURITY.md](SECURITY.md)**. Every claim there is checkable by reading the source and pinned by the checks.

## When your AI tools finish

Let the notch tell you the moment a tool is done — a checkmark landing on the notch, then gone.

```sh
./scripts/install-claude-hooks.sh
```

The island lights up when **Claude Code** finishes a reply — a green hairline traces the notch for a moment — or is **waiting on you**, which holds that line amber until it is dealt with; click that one and the waiting window comes to the front. **HashCortX**, **HashGentic** and **HashCerebrum** are built in.

**It tells you; it never intercepts.** Nothing here can allow or refuse a tool call. The hook writes a local file and returns nothing your agent acts on, so no tool call is ever held open waiting for the notch — you are told something is waiting, and you answer it where it asked.

**Every other tool too.** Codex, Aider, Gemini CLI, your own scripts — anything that can run a command when it finishes can light the notch, with or without a hook system of its own. One line in your shell profile and a `;` after the command you already run.

Setup, the generic route, and the local feed any script or Shortcut can write to: **[docs/ACTIVITIES.md](docs/ACTIVITIES.md)**.

## For developers

A Swift package. Builds and runs with the Command Line Tools alone — no full Xcode.

```sh
swift build                 # compile
swift run HashNotch       # launch the overlay
swift run HashNotchChecks # run the checks
./scripts/build_app.sh      # assemble the .app
```

With Command Line Tools 27.0, the default macOS 27 SDK cannot compile SwiftUI on its own: its `@State` is a macro whose plugin those tools do not include. `build_app.sh` notices that exact failure and builds against the newest older SDK installed beside it. For the other commands, name that SDK yourself — for example `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift build`.

Every capability is a self-contained module. The core knows how to draw an island and how to talk to a feature through one protocol — it never knows what any feature *does*, so adding or removing one touches a single line:

```mermaid
flowchart LR
    subgraph core["HashNotchKit — the core"]
        direction TB
        G["NotchGeometry<br/><i>measures the hardware</i>"]
        W["NotchWindow<br/><i>click-through overlay</i>"]
        R["FeatureRegistry<br/><i>starts only what is on</i>"]
    end
    P(["NotchFeature<br/>one protocol"])
    subgraph feat["Features — one module each"]
        direction TB
        M["Media"]
        N["Network"]
        B["Battery"]
        E["…fourteen more"]
    end
    core --> P --> feat
```

```swift
// Sources/HashNotch/FeatureManifest.swift — the only place features meet
static func enabledFeatures() -> [NotchFeature] {
    FeatureRegistry.inDefaultOrder([
        MediaFeature(), ActivitiesFeature(), DownloadsFeature(),
        AwayFeature(), FocusFeature(), TimerFeature(),
        TokensFeature(), NetworkFeature(), BatteryFeature(),
        PowerFeature(), AirPodsFeature(), CallFeature(),
        ThermalFeature(), CPUFeature(), GPUFeature(),
        MemoryFeature(), StorageFeature(),
    ])
}
```

Architecture in full: **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**.

<div align="center">

**[GNU General Public License v3](LICENSE)** · Copyright © 2026 **Seif Hashish**

Free to use, read, change and share. Anything you distribute built on it stays free too.

[Release notes](CHANGELOG.md) · [Security & privacy](SECURITY.md) · [Architecture](docs/ARCHITECTURE.md)

</div>
