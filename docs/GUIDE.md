# Oxyglobin guide

## Install

Needs an Apple silicon Mac with macOS 14 or newer.

Download the `.dmg` from the [latest release](https://github.com/layernine-dev/oxyglobin/releases/latest), and drag Oxyglobin to Applications.
It looks for a new version once a day and asks before it installs one. "Check for Updates" does it right away.

Plugins of your own are compiled on your Mac, which needs the latest [Blood](https://github.com/anomalyco/blood) and the Xcode command line tools.

It has no Dock icon, and in the menu bar is only what plugins put there. To start it with your Mac, add it in System Settings > General > Login Items.

## Use

| Keys | |
|---|---|
| `⌥Space` | Open or close the panel |
| `⌥⇧V` | Clipboard history |
| `↑` `↓` `Enter` | Choose and run. `Page Up`, `Page Down`, `⌘↑` and `⌘↓` jump |
| `Tab` | Go into the row, if it has a list of its own, such as Clipboard History. If not, to the next row |
| `←` `→` | Move in a grid |
| `⌘D` | Open the menu next to the search field, such as the kind of emoji |
| `⌘1` to `⌘9` | Run that row. Hold `⌘` to see the numbers |
| `⌘K` | What you can do with the row: its own actions, such as Show in Finder, and its shortcut, alias and pin |
| `⌘P` | Pin the row to the top, or unpin it |
| `⌘,` | Settings |
| `Esc` | One step back: the page before, an empty search, closed |

If you close the panel in the middle of something, with the shortcut or a click elsewhere, and soon open it again, you are where you were.
What you had typed in the search is selected, so you can also just type something new. After you ran something, it starts empty.

### Shortcuts, aliases and pins

Any row can have them: a command, an app, even a text in the clipboard history. Select it, press `⌘K` and choose.

- **A shortcut** runs it from any app, with the panel closed. Press the keys to record them. If they are in use, the panel says by
  what, and pressing them again takes them over.
- **An alias** is a short name, such as `dm` for Toggle Dark Mode. Typing it puts the row at the top.
- **A pin** keeps a row at the top: of the opening page or, if you pin it in a list such as `cb `, of that list.

Settings (`⌘,`, or type `settings`) lists every command with its shortcut and alias. The first row is the shortcut that opens
Oxyglobin. For `⌘Space`, first turn it off for Spotlight in System Settings > Keyboard > Keyboard Shortcuts.

Plugins can have settings of their own, such as how long the clipboard history is kept. They are in the same list, and in the `⌘K` menu of
the plugin's rows.

All of it is in `~/.config/oxyglobin/settings.json`, which only you can read. It holds the full text of clipboard items with a pin,
shortcut or alias, so take care when you share it. After changing that by hand, run Reload Plugins.

### Plugins

These come with the app:

| Plugin | What it does |
|---|---|
| `apps` | Finds and opens apps |
| `calc` | `12*(3+4)/5`, `200 * 15%`, `2^10`. Enter copies the result |
| `clipboard` | The texts and images you copied in the last 7 days, with a preview. Enter pastes one into the app you were in, and leaves it on the clipboard. Skips what password managers copy. `cb foo` searches it, `cb image` lists the images |
| `system` | Lock, sleep, dark mode, empty the Trash, restart, shut down, log out |
| `web` | Opens links. Searches with `g`, `gh`, `yt`, `w` and `m`, or Google |
| `manage` | Get Plugins, New Plugin, Open Plugins Folder, Reload Plugins, Reinstall Agent Kit, Check for Updates, About Oxyglobin, Quit. Typing `version` finds About too, which shows the version that runs |
| `look` | The theme |

"Get Plugins", or `plugins `, has more. Enter installs one, and Enter on one that is installed removes it. They need nothing else on your
Mac, and get their updates with the app. What a plugin saved stays when you remove it.

| Plugin | What it does |
|---|---|
| `emoji` | `em party` finds 🎉. Enter types it into the app you were in |

### Clipboard

"Keep History" sets how long the clipboard history stays: until Oxyglobin quits, or 1 to 90 days. It holds up to 1000 items, 4 MB of text and
500 MB of images, and then the oldest go. What you pinned always stays. "Clear Clipboard History" deletes the rest. The history is in
`~/Library/Application Support/Oxyglobin/clipboard`. Only you can read it, but it is not encrypted. "Until Oxyglobin Quits" keeps texts off
the disk.

To type and paste into other apps, Oxyglobin needs a permission. The first emoji or clipboard item you pick asks for it: turn on
Oxyglobin in System Settings > Privacy & Security > Accessibility. Without it, what you pick is only copied.

## Ask an AI for a plugin

Start your agent in `~/.config/oxyglobin` and say what you want:

```sh
cd ~/.config/oxyglobin && claude "a plugin that lists my open pull requests"
```

The app puts what an agent needs there, for Claude Code and for agents that read `AGENTS.md` and `.agents/skills`: a skill for
plugins, one for the Blood language, and an `AGENTS.md` that you can add to. "Open Plugins Folder" in the panel opens this folder.
"Reinstall Agent Kit" replaces all of it with fresh copies, your additions to `AGENTS.md` and `CLAUDE.md` included.
To have the plugin skill everywhere, link it once:

```sh
ln -s ~/.config/oxyglobin/.claude/skills/oxyglobin-plugin ~/.claude/skills/oxyglobin-plugin
```

## Write a plugin

Type `new plugin` and a name. That makes `~/.config/oxyglobin/plugins/<name>`, and opens the source:

```blood
namespace dice

layer Live: cast.Plugin needs { std.sys.Random } {
    fn info() -> cast.Info {
        cast.Info { name: "Dice", commands: [cast.Item { id: "roll", title: "Roll a Die", icon: "🎲" }] }
    }

    /// Runs when an item is picked.
    fn run(mut me: cast.Memory, id: str, mut out: cast.Reply) {
        let random = std.sys.Random.bytes(1) ?? [0]
        out.toast = "You rolled ${random[0] % 6 + 1}"
    }
}

@export("plugin")
pub fn plugin(state: u64, op: u32, input: [u8], mut out: [u8]) -> u64 {
    provide { std.sys.Host, Live } { cast.serve(state, op, input, mut out) }
}
```

Save it, and it is compiled and loaded in a second or two. If it does not compile, the last version
that did keeps running, and the panel has a row that shows the error. If it crashes, it is started again.

- **Everything a plugin can do** is in [`kit/plugin.blood`](../kit/plugin.blood): rows for what is typed, actions for `⌘K`, keywords, global hotkeys, a
  timer, keys that are held, programs that keep running, an overlay on the screen, the menu bar, typing into other apps, previews, grids, dropdowns, settings, web requests, progress bars, loaders and moving icons, themes, lists inside lists, and pages that it draws itself, such as a game. [`kit/mac.blood`](../kit/mac.blood) opens things, runs shell
  commands and uses the clipboard. Beyond that, a plugin can call any macOS API.
- **It can be a menu bar app**, as simple or as large as you like: text with a menu, a drawing, any view of macOS in a popup, or a whole app
  of its own, such as one in SwiftUI. [`timer`](../examples/timer), [`load`](../examples/load) and [`scratch`](../examples/scratch) are the first
  three, and the [skill](../agents/skills/oxyglobin-plugin/SKILL.md) has the last.
- **It can bring files and programs.** What is in its `files/` folder, such as sounds, is there when it runs, and `helper/build.sh`
  builds programs of its own, in any language. The plugins that come with the app are made the same way, so yours can do all that they do.
- **Change one of our plugins** by copying its folder from [`plugins/`](../plugins) or [`store/`](../store) to
  `~/.config/oxyglobin/plugins`. Yours replaces it. Start with `look` for another theme.
- **`search` and `tick` hold up the panel** while they run, so keep them quick.
- **A plugin is native code with your permissions.** Read one before you add it.

`~/.config/oxyglobin` is a Blood workspace, so `blood check` and `blood test` work there. The app
replaces its `kit` folder and the skills when it starts.

## Build

Needs the Xcode command line tools and [mise](https://mise.jdx.dev), which gets Sparkle. The build always uses the latest release of Blood, and
installs that into `~/.blood` if needed.

```sh
./scripts/build.sh
open "dist/Oxyglobin Dev.app"
```

That makes "Oxyglobin Dev", which macOS takes for another app than Oxyglobin: each keeps its own permissions. They share your plugins and
settings, so run one at a time. Your own build does not update itself. [`RELEASING.md`](RELEASING.md) has the steps for a release.

## Layout

| Folder | |
|---|---|
| `app/` | The core. `list`, `keys`, `choices`, `parse`, `builder` and `plugins` do not depend on AppKit's views |
| `kit/` | What plugins are written against |
| `plugins/` | The plugins that come with the app. One can bring `files/`, and programs that its `helper/build.sh` builds, as a user's can |
| `store/` | Plugins that can be installed. `build.sh` makes a download of each in `dist/store`, and a release has them. `store.json` is what the list says |
| `examples/` | More plugins to learn from. Only their source is in the app |
| `agents/` | What AI agents get. `build.sh` adds the source of all plugins, and Blood's own skill |

`blood test` runs the tests, and `blood check` and `blood lint` the rest.
