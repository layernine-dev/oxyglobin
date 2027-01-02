<h1 align="center">Oxyglobin</h1>

<p align="center">A fast macOS launcher, paste history and text expander where everything is a plugin, written in
<a href="https://github.com/anomalyco/blood">Blood</a>.</p>

It needs an Apple silicon Mac with macOS 26 or newer. Press `⌥Space` to open it: it finds apps, calculates, searches the web and
keeps what you copied. To add something else, describe it to your AI agent:

```sh
cd ~/.config/oxyglobin && claude "a plugin that lists my open pull requests"
```

See the [guide](docs/GUIDE.md) for shortcuts, settings, writing plugins and building the app.

## What runs in its veins

Oxyglobin itself is only the bloodstream. Everything it carries is a plugin, and you can turn off each one.

| | |
|---|---|
| ![Seven copied texts, two of them collected](docs/pictures/clipboard.jpg) | ![Four files with "invoice" in their name](docs/pictures/files.jpg) |
| ![100 US dollars in euros](docs/pictures/calc.jpg) | ![A drop of blood and three vampires](docs/pictures/emoji.jpg) |
| ![The text of a snippet](docs/pictures/snippets.jpg) | ![Commands for half of the display](docs/pictures/windows.jpg) |

In the blood from birth:

| Plugin | What it does |
|---|---|
| **Apps** | Finds and opens your apps, and learns which ones you crave |
| **Calculator** | Percent, units, currencies and time zones: `20% off 150`, `5 km to mi`, `100 usd to eur`, `15:00 Berlin in Tokyo` |
| **Clipboard** | Never forgets what you copied, not even the text in pictures. Collect several items and paste them together, or paste one as JSON, in capitals or in `snake_case`. A Markdown table becomes a picture for iMessage, or rich text. Keys and tokens it recognizes do not get in |
| **Snippets** | Turns short words into long texts, files or the output of a script, in any app |
| **System** | Dark mode for creatures of the night. Also lock, sleep, restart and an empty Trash |
| **Web** | Opens links, and searches Google, GitHub, YouTube and more |

By transfusion, from "Get Plugins":

| Plugin | What it does |
|---|---|
| **Emoji** | `em blood` finds 🩸 and 🧛 |
| **File Search** | `fi invoice` finds files by name, and only when you ask for files |
| **Windows** | Puts the window in front into a half, a third or a quarter of the display |
| **[Magnetic Windows](docs/GUIDE.md#magnetic-windows)** | Joins windows across apps so you can rearrange, move and resize them as a group |
| **Menu Commands** | `mc zoom` finds a command in the menus of the app in front |
| **Menu Bar Icons** | Hides icons in the menu bar, and opens their menus from the panel |
| **[Keep Awake](docs/GUIDE.md#keep-awake)** | Keeps your Mac up all night with `awake 2h` or `awake until 18:00`, and shows a cup in the menu bar for as long |
| **[Timers and Alarms](docs/GUIDE.md#timers-and-alarms)** | `timer 10 min tea`, `alarm 7:30 weekdays`, `remind me to call Mum at 5pm` |
| **Processes** | `kill node` and `port 3000` find what runs, and end it |
| **Sound Switcher** | `use airpods` changes the speaker or the microphone |
| **Projects** | `pro shop` opens what you worked on last, from Git, VS Code and JetBrains |
| **[Recipes](docs/GUIDE.md#recipes)** | Weather, packages, games and about 500 more from [Bloodcast-extensions](https://github.com/ChloeVPin/Bloodcast-extensions). Each is a few lines of text, and you can write your own |
| **Ask the Goblin** | `goblin shall I deploy on Friday?` |

[![Three windows snap together, switch layouts and follow a drag on elastic threads](docs/pictures/magnetic-windows.webp)](docs/pictures/magnetic-windows.mp4)

[Watch Magnetic Windows up close (26.5 seconds, MP4, 60 fps)](docs/pictures/magnetic-windows.mp4)

## Low blood pressure

It stays fast and small. These limits are met or beaten after every change, on a Mac with an A18 Pro:

| | Limit |
|---|---|
| Finding everything for a key you typed, with all plugins | 56 µs |
| Searching a full clipboard history: 1000 items, 4 MB of text | 0.49 ms |
| Memory at rest, after a few searches | 58 MB |
| Processor at rest | 0.4 % |
| Size of the app | 10 MB |

Oxyglobin is built on [Bloodline](https://github.com/saeedvaziry/bloodline) by Saeed Vaziry, which made the panel, the plugin loader and
most of the kit. What runs the recipes is from [Bloodcast](https://github.com/ChloeVPin/Bloodcast) by chloevpin. All have the
[MIT](LICENSE) license.
