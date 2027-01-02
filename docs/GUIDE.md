# Oxyglobin guide

## Install

Needs an Apple silicon Mac with macOS 26 or newer.

```sh
brew install --cask layernine-dev/tap/oxyglobin
```

Or download the `.dmg` from the [latest release](https://github.com/layernine-dev/oxyglobin/releases/latest), and drag Oxyglobin to Applications.
It looks for a new version once a day and asks before it installs one. "Check for Updates" does it right away.

Plugins of your own are compiled on your Mac, which needs the latest [Blood](https://github.com/anomalyco/blood) and the Xcode command line tools.

It has no Dock icon. The goblin in the menu bar opens the panel, and plugins can put more there. It has the color of the menu bar, or is always red: pick that in the settings under "Oxyglobin". Until you have run something, it also opens by itself when Oxyglobin starts. To start it with your Mac, add it in System Settings > General > Login Items.

## Use

| Keys | |
|---|---|
| `⌥Space` | Open or close the panel |
| `⌥⇧V` | Clipboard history |
| `⌥⇧Space` | Search the snippets |
| `↑` `↓` `Enter` | Choose and run. `Page Up`, `Page Down`, `⌘↑` and `⌘↓` jump |
| `Tab` | Go into the row, if it has a list of its own, such as Clipboard History. If not, to the next row |
| `←` `→` | Move in a grid |
| `⌘D` | Open the menu next to the search field, such as the kind of emoji |
| `⌘1` to `⌘9` | Run that row. Hold `⌘` to see the numbers |
| `⌘K` | What you can do with the row: its own actions, such as Show in Finder, and its shortcut, alias and pin |
| `⇧⌘V` | In the clipboard history: other ways to paste the text, such as Markdown as a picture |
| `⌘P` | Pin the row to the top, or unpin it |
| `⇧↩` | Collect the row, in lists such as Clipboard History. Then `Enter` runs all that are collected, and `Esc` lets go of them |
| `⌘,` | Settings |
| `Esc` | One step back: the page before, an empty search, closed |

If you close the panel in the middle of something, with the shortcut or a click elsewhere, and soon open it again, you are where you were.
For 30 seconds you go on typing where you were, such as with the next number to add. After that, what you had typed is selected, so you
can also just type something new. After you ran something, it starts empty.

Oxyglobin learns what you pick. What you use often moves up, and most of all for the words you typed: if you type `s` and always pick
Slack, then Slack comes first for `s`. One wrong pick does not change that. An alias still always wins. This is in
`~/.config/oxyglobin/usage`, with what you typed for apps, commands, emoji and snippets, and only you can read it. It never has more
than 1000 items and 500 searches. To forget it all, quit Oxyglobin and delete the file.

### Shortcuts, aliases and pins

Any row can have them: a command, an app, even a text in the clipboard history. Select it, press `⌘K` and choose.

- **A shortcut** runs it from any app, with the panel closed. Press the keys to record them. If they are in use, the panel says by
  what, and pressing them again takes them over.
- **An alias** is a short name, such as `dm` for Toggle Dark Mode. Typing it puts the row at the top.
- **A pin** keeps a row at the top: of the opening page or, if you pin it in a list such as `cb `, of that list.

Settings (`⌘,`, or type `settings`) starts with the shortcut that opens Oxyglobin, and then has a row for each plugin. Enter opens it:
there you turn the plugin off or on, change its settings, and give its commands a shortcut or an alias. Typing finds all of that at once. For `⌘Space`, first turn it off for Spotlight in System Settings > Keyboard > Keyboard Shortcuts.

Plugins can have settings of their own, such as how long the clipboard history is kept. They are in the same list, and in the `⌘K` menu of
the plugin's rows.

All of it is in `~/.config/oxyglobin/settings.json`, which only you can read. It holds the full text of clipboard items with a pin,
shortcut or alias, so take care when you share it. After changing that by hand, run Reload Plugins.

### Plugins

You can turn each plugin off and on in Settings. What you chose for it is kept.

These come with the app:

| Plugin | What it does |
|---|---|
| `apps` | Finds and opens apps |
| `calc` | `12*(3+4)/5`, `1000-10%`, `5 km to mi`, `100 usd in eur`, `3pm pst in est`. Enter copies the result. See [Calculator](#calculator) |
| `clipboard` | The texts, images and files you copied in the last 7 days, with a preview. Enter pastes one into the app you were in, and leaves it on the clipboard. Skips what password managers and text expanders copy. "Paste as Plain Text" (`⌥⇧⌘V`) pastes without fonts and colors. In Settings, "Clean Copied Links" takes parameters out of links that only track you. `cb foo` searches it, `cb image` lists the images |
| `snippets` | Puts texts, files and the output of scripts in place of short words that you type in any app. `sn ` searches them. See [Snippets](#snippets) |
| `system` | Lock, sleep, dark mode, empty the Trash, restart, shut down, log out |
| `web` | Opens links. Searches with `g`, `gh`, `yt`, `w` and `m`, or Google |
| `manage` | Get Plugins, New Plugin, Open Plugins Folder, Reload Plugins, Reinstall Agent Kit, Check for Updates, About Oxyglobin, Quit. Typing `version` finds About too, which shows the version that runs |
| `look` | The theme |

"Get Plugins", or `plugins `, has more. Enter installs one, and a second Enter on one that is installed removes it. They need nothing else on your
Mac, and get their updates with the app. What a plugin saved stays when you remove it.

| Plugin | What it does |
|---|---|
| `emoji` | `em party` finds 🎉. Enter types it into the app you were in |
| `files` | `fi invoice 2026` finds files by name. See [File search](#file-search) |
| `windows` | Puts the window in front into a half, a quarter or a third of the display. See [Windows](#windows) |
| `magnets` | Joins floating windows across apps. See [Magnetic Windows](#magnetic-windows) |
| `commands` | `mc zoom` finds commands in the menus of the app in front, and Enter picks one. See [Menu commands](#menu-commands) |
| `menubar` | Hides icons in the menu bar, and opens their menus from the panel. See [Menu bar icons](#menu-bar-icons) |

### Screen sharing

"Hide in Screenshots and Screen Sharing" in Settings asks macOS to leave out the panel, its messages, and what plugins show at the bottom of the
screen or below the menu bar. It is off at first. You still see all of it yourself.

Do not rely on it for secrets. It is a request, and macOS does not promise that apps follow it: people report that newer ways of recording
still show such windows. On macOS 27.3 it worked in our test with screenshots and with the way of recording that Apple gives
to apps, but not every app was tried. So try it once with the app that you share with. It never covers the items in the menu bar, windows
that a plugin makes itself, text that is already in another app, or a camera.

### Which plugins may run

A plugin runs inside Oxyglobin, with its permissions, so it could read what you type. Two checks are made before one is loaded:

- **Plugins from "Get Plugins"** have to be, file by file, what belongs to your version of Oxyglobin. One that something else changed is
  not loaded but downloaded again, and one that is not in the list is never loaded. After an update of the app the old versions wait until
  the new ones are here, so that takes a connection.
- **Plugins in `~/.config/oxyglobin/plugins`** are neither compiled nor loaded until you allow them. The opening page then has a row "Allow
  the new plugin …?", which can show you the files first. Oxyglobin asks once for each name. Later changes to an allowed plugin just run, so that you
  or an AI can work on it. What you make with "New Plugin" is allowed, and so is what already ran when this question was new.

This notices a plugin that you did not put there: from an installer, a script or files that you copied. It does not stop a program that is after
Oxyglobin itself and runs as you: that can change a plugin you allowed, what was compiled from it, or the list of allowed plugins in
`settings.json`. Allowing a plugin is also no check of what it does.

### Calculator

| Type | And get |
|---|---|
| `1000-10%`, `20% off 150`, `15% of 80` | 900, 120 and 12. `200 * 15%` is 30, and `150 - (10% + 10%)` is 120 |
| `5 km to mi`, `72 F in C`, `5 ft 11 in in cm` | Lengths, weights, temperatures, volumes, areas, speeds, times, and data as in `100 Mbit/s in MB/s` |
| `100 usd to eur`, `€20 in $` | Currencies, with the day that the rate is from |
| `3pm pst in est`, `15:00 Berlin in Tokyo`, `15:00 in Tokyo`, `time in Tokyo` | Times in other places, with summer time. The day is today |

`to`, `in` and `nach` all work, and so do German names, such as `3 Meilen nach km`. `5,5` is five and a half, but `1,200` is 1200. Enter copies
the number, and `⌘K` can also copy it with its unit.

`PST`, `CET` and the like stand for the time that people there have, so in summer they mean `PDT` and `CEST`. The row says which one it is.

Exchange rates come from [Frankfurter](https://frankfurter.dev), which has them from central banks. While you type an exchange, Oxyglobin gets all
rates if its own are older than six hours. It never sends what you typed. Without a connection it uses the last ones.

### Clipboard

"Keep History" sets how long the clipboard history stays: until Oxyglobin quits, or 1 to 90 days. It holds up to 1000 items, 4 MB of text (with that in pictures) and
500 MB of images, and then the oldest go. What you pinned always stays. "Clear Clipboard History" deletes the rest. The history is in
`~/Library/Application Support/Oxyglobin/clipboard`. Only you can read it, but it is not encrypted. "Until Oxyglobin Quits" keeps texts off
the disk.

API keys, access tokens and private keys that you copy stay on the clipboard, but do not get into the history. It knows them by how they
start and how long they are, so not every secret, and no passwords. "Skip Copied Keys and Tokens" in the settings turns this off.

**Text in pictures:** typing also finds a picture by the text in it, such as an error message in a screenshot. macOS reads it on your Mac, a moment
after you copied the picture, and nothing is sent anywhere. The text is saved with the history. Pictures that you copied as files in the
Finder are only found by their name.

**Several at once:** `⇧↩` collects the selected item and goes on to the next one. The number at its right says in which order they are pasted.
You can search for something else in between, and `⇧↩` again takes an item out. `Enter` pastes all of them, each on a new line, or
with what you choose under "Between Collected Texts" in the settings. Pictures and files are pasted together as files. An app cannot take
those and texts at the same time, so if you collected both, the first is pasted and the others wait.

"Paste Later, One per Press" in the `⌘K` menu has all of them wait. Then each `⌃⌥V` pastes the next one, such as into the fields of a form.
What waits is forgotten when Oxyglobin quits. "Delete from History" there works for all that you collected too.

Of files it keeps only where they are, so one that you delete or move cannot be pasted any more.

To type and paste into other apps, Oxyglobin needs a permission. The first emoji, snippet or clipboard item you pick asks for it: turn on
Oxyglobin in System Settings > Privacy & Security > Accessibility. Without it, what you pick is only copied.

"Paste As…" (`⇧⌘V`, or in the `⌘K` menu) of a text lists other ways to write it: readable JSON, capitals, `snake_case`, sorted lines, Base64 and more.
For a color that is Hex, RGB and HSL. "Change Copied Text" does the same with what you copied last.

For Markdown, such as a table from an AI agent, the first two are "Picture" and "Rich Text". The picture is for chats that have no tables,
such as iMessage. It is dark, or what you choose under "Pictures of Markdown" in
the settings. It is drawn on your Mac, loads nothing from the web, and is also in the history afterwards. Rich text is for Mail, Notes,
Pages and the like. "Paste Markdown as Picture" and "Paste Markdown as Rich Text" do it right away with what you copied last, and you can
give them a shortcut in the settings.

### Snippets

"Open Snippets Folder" opens `~/.config/oxyglobin/snippets`. Each `.toml` file in it can have any number of snippets, and saved changes
count at once. If a file has a mistake, Oxyglobin says where, and the other snippets keep working.

```toml
[[snippet]]
trigger = ":sig"                       # or triggers = [":sig", ":gruss"]
text = """
Best regards,
{{cursor}}"""                          # the cursor goes here

[[snippet]]
trigger = "brb"
text = "be right back"
word = "both"                          # only as a whole word. Also "left" and "right"
case = true                            # Brb gives "Be right back", and BRB gives "BE RIGHT BACK"

[[snippet]]
trigger = ":invoice"
text = "Invoice {{number}}, due on {{due}}"
vars = [
    { name = "number", ask = "Number" },
    { name = "due", date = "%d.%m.%Y", offset = 1209600 },
]

[[snippet]]
regex = ":sum (?P<a>\\d+) (?P<b>\\d+);"
label = "Sum"
shell = 'expr "$a" + "$b"'

[[snippet]]
label = "Louder"                       # no trigger: give it a shortcut with ⌘K
script = ["~/bin/volume", "up"]
```

| A snippet has one of | |
|---|---|
| `text` | With `{{name}}` for each variable, `{{clipboard}}`, and `{{cursor}}` |
| `image`, `file` | The path of a picture, GIF or video, or of any other file. A GIF keeps moving |
| `script`, `shell` | A program with its arguments, or a line for the shell. Its output is inserted: a text, or the path of a file that is then inserted itself. Without any output, only the trigger is deleted |

| And it can have | |
|---|---|
| `vars` | Values for the text, by name: `date` (`%Y-%m-%d`, `%H:%M`, `%V` for the week, …) with an `offset` in seconds, `clipboard = true`, `ask` with `normal` or `choices`, `shell` and `script`. Later ones can use the ones before |
| `apps`, `not_apps` | Where it works, by bundle identifier. `com.apple.*` is all that start like this. Elsewhere the search does not show it either |
| `insert` | `"keys"` or `"paste"`. Normally short lines are typed, and the rest is pasted |
| `private` | `true` for passwords. The list does not show the text, and clipboard histories do not keep it. At the top of a file it counts for all of it. Such a file should be readable only by you: `chmod 600` |
| `timeout` | Seconds for each command, normally 10 |

In a `shell` line, a variable is `"$name"`, in quotes. In the arguments of a `script` it is `{{name}}`, but not in one that is itself a
program, such as the one after `-c`: there it is `"$name"` too.

While a command runs, a wheel turns at the bottom of the screen, and `Esc` stops it. If you type, click or change the app before it is done,
or are in a password field by then, nothing is inserted. After a snippet the clipboard has again what it had before.

For an app that loses typed keys, such as the window of another computer, a rule makes all snippets paste:

```toml
[[app]]
app = "com.example.remote"
insert = "paste"
```

Snippets do not work in password fields, or while an app such as a terminal turns on "Secure Keyboard Entry", because macOS then tells
nobody what is typed. You can still pick one with `⌥⇧Space`.

**From Espanso:** [`scripts/import-espanso.py`](../scripts/import-espanso.py) takes over your matches. Without `--write` it only says what it
would do. It never shows your texts.

### Menu bar icons

"Menu Bar Icons" is in "Get Plugins", and needs macOS 27. "Hide Menu Bar Icons", or "Hidden Apps" in its settings, lists the apps, and
typing searches them. Enter hides one, or shows it again. The first time, macOS has you pick the file in which it keeps this: it is already selected, so choose "Allow".

To use a hidden app, type its name and press Enter on the row "In the menu bar". Its menu is then in the panel, and typing searches it.
`menu ` lists all hidden apps that run. If an icon has no menu but opens a window, it comes back for a moment, is clicked, and is hidden
again. `⌘K` on the row has "Right-Click the Icon", for apps that keep a menu there. This needs the Accessibility permission.

It turns the switches in System Settings > Menu Bar off, and on again when you turn the plugin off, remove it or quit Oxyglobin. If
Oxyglobin crashes, the icons stay hidden until it runs again, or until you turn them on there. An app that was started while it was hidden
shows its icon for a moment when you first open its menu.

If macOS does not follow, "Restart the Menu Bar" helps. Apple does not document these switches, so an update of macOS can break this. Then
the plugin changes nothing. How they are stored comes from CapyBar, which is under the MIT license.

### Links

Shortcuts, scripts and other apps can open Oxyglobin with a link, such as with the action "Open URLs", or `open` in a terminal:

| Link | What it does |
|---|---|
| `oxyglobin://open` | Opens the panel |
| `oxyglobin://search?q=red%20panda` | Opens it with this text in the search field |
| `oxyglobin://list/emoji` | Opens the list of a plugin's keyword. `?q=cat` searches it |
| `oxyglobin://run/system/Toggle%20Dark%20Mode` | Runs a command of a plugin |

To get the link of a command, select it, press `⌘K` and choose "Copy Link". For links of your own, write a space as `%20`, and other special
characters in the same way: a `+` stays a plus. `open -g` leaves the app in front where it is, which is best for a command that needs no panel.

Any web page can open such a link too, and most browsers only ask once. So a link can do less than you:

- Most commands are only shown, and run when you press Enter. Only what does no harm runs at once, such as Toggle Dark Mode. Emptying the Trash,
  shutting down and the like cannot be run by a link at all. The plugin decides which it is.
- A text to search for is never run. If a plugin would look it up on the web, or with another program, that waits until you press Enter or type.
- For a moment after a link, Enter does nothing, in case you were typing in another app.
- A link with a mistake in it does nothing, and Oxyglobin says so.

### File search

"File Search" is in "Get Plugins". `fi ` lists the files that you opened in the last 30 days, and typing searches all by name: whole names
first, then what you used lately. The order of the words does not matter. One or two letters only find the starts of words. Files are never
in the normal search.

Enter opens one. `⌘K` has Show in Finder, Paste into the App in Front, Copy File and Copy Path.

It asks the index of Spotlight, and keeps nothing itself. So it does not find what Spotlight leaves out, such as folders under System
Settings > Spotlight > Search Privacy. It looks in your home folder with iCloud Drive, and skips hidden folders, `node_modules` and the rest of
`~/Library`. "Where to Look" in its settings changes that to the whole Mac, with `~/Library`.

### Magnetic Windows

Install **Magnetic Windows** from **Get Plugins** and run **Start Magnetic Windows**. Allow control of the apps you want to join.
If no prompt appears, open **System Settings → Privacy & Security → System & App Protection Override**.
Use **+ → Oxyglobin → Choose Apps** and add the apps there. Then drag again. Drag a title bar near another window on the same display. Pause until the two rims
join, then release. Drag a third window to the bottom of the right one to share that column. The group grows into available space as the two windows settle.

- Rest the pointer at the center of the active group’s top edge for a moment. Click a miniature to rearrange
  the windows inside the same rectangle. Two windows offer **Columns** or **Rows**. With three or more,
  **Columns** puts them side by side, **Main + Stack** keeps the first window tall on the left, and **Bento**
  keeps the last one tall on the right. Move away to dismiss the picker. Dimmed layouts need more space.
- Drag any member by its title bar. The others follow and settle into place after release. Fine colored threads appear only when you pull the windows apart. Drag a window edge along a seam to move the divider.
  Drag an outside edge to resize the group. Apps can limit the sizes they accept.
- Hold ⌥ while dragging to pull a window out or to pass another window without joining.
- Use **Minimize Window Group** and **Restore Window Group** to put the group away and bring it back.
- In the plugin settings, pick a magnet color (Blood Red by default) and snap distance. Enable **Adaptive Window Layout**
  to size the focused window using scroll areas and control bounds where available. Otherwise it keeps its
  current proportions and size within the available space. Manually resized windows keep their chosen size.
  A group moves as one rectangle and keeps its split ratios. Covered windows move only when needed to
  expose a clickable title bar, where space permits. **Screen Margin** and **Exposed Title Bar** control
  the inset and the width to keep visible. Run **Start Magnetic Windows** again to apply changes immediately.
- **Stop Magnetic Windows** leaves the windows in place and forgets the groups. Groups last until you stop the
  plugin or quit Oxyglobin. Enable **Start with Oxyglobin** to activate it automatically next time.

### Windows

"Windows" is in "Get Plugins". Type `window` for its commands: halves, quarters, thirds, maximize, center, next display, and back to where the
window was. They have no shortcuts until you give them some with `⌘K`. This needs the Accessibility permission.

"Back to Where It Was" is for the last place that you gave the window yourself, until Oxyglobin quits. On a display that stands upright, the
thirds are on top of each other. A window in full screen cannot be moved, and some apps have windows that do not get as small as a third.

### Keep Awake

Get it with "Get Plugins". Type `awake` and a space for a list, or `awake 2h`, `awake 45` (minutes), `awake until 18:00` or
`keep awake for 3 hours`. "Toggle Keep Awake" can have a shortcut. It ends with Oxyglobin, and closing the lid still puts a Mac to sleep.

While it is on, a red cup is in the menu bar. A click shows how long it still takes, and there you can change that, keep the display on too, or
turn it off.

### Timers and alarms

`timer` and a space lists them. Type `10 min tea`, `7:30 weekdays`, `tomorrow 9am call Mum`, `every monday 8:00 bins` or, in German, `halb acht`
and `in 20 min Tee`. Without the keyword, `alarm 7:30` and `remind me to call Mum at 5pm` work too.

One that is due rings, and its name stays in the menu bar until you click it. The menu there has "5 More Minutes". All are kept when Oxyglobin
restarts. A timer that runs keeps the Mac from falling asleep by itself. An alarm does not, because it can be days away: one that came while
the Mac slept is told when it wakes up, without a sound.

### Processes

`kill` and a space lists what you run, with what it uses. An app counts with all of its helpers. Enter asks an app to quit, as `⌘Q` does. Anything
else needs a second Enter. "Force Quit" is in the `⌘K` menu. `port 3000` finds what holds that port, and in which folder it was started. Only
your own processes are there, and parts of macOS are shown but never ended.

### Projects

`pro` and a space lists the folders you worked on, the latest first: Git repositories in `~/dev`, `~/Developer`, `~/Code`, `~/Projects`, `~/src`,
`~/repos`, `~/git`, `~/work`, `~/workspace`, `~/GitHub` and `~/Sites`, and what VS Code, its relatives and the apps of JetBrains had open. Those open in the app that had
them. A setting says which app opens the rest.

### Recipes

A recipe is a text file that asks a site and says which rows to show, or that only reckons. Type `rx` and a space to find one. The pane next to
the list says which sites it may ask, and Enter installs it. Then find it by name, or type `rx crates: serde`. More to do is in the `⌘K` menu, also
its settings and "Remove Recipe".

They come from [Bloodcast-extensions](https://github.com/ChloeVPin/Bloodcast-extensions), the collection of
[Bloodcast](https://github.com/ChloeVPin/Bloodcast), and are made for it. Oxyglobin offers the ones that it can run: about 500 that only
read public pages or work offline. It does not run those that need a key or an account, send something, use other apps or start programs.

To write your own, make a folder in `~/.config/oxyglobin/recipes` with two files. `quakes/about.txt`:

```
name Earthquakes
needs internet earthquake.usgs.gov
command quakes Earthquakes Today
```

And `quakes/recipe.txt`:

```
[quakes]
fetch https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/4.5_day.geojson
each features
  row {properties.place}
  note {properties.mag|decimal:1}
  open {properties.url}
end
```

Type `rx` and a space to have it read. [How recipes work](https://github.com/ChloeVPin/Bloodcast/blob/main/docs/recipes.md) has all the words.
A recipe asks only the sites that `needs internet` names, over https.

### Menu commands

"Menu Commands" is in "Get Plugins". `mc ` lists what the menus of the app in front have to offer now, without the Apple menu, and typing
searches it, also by the name of the menu: `mc view zoom`. Enter picks one. With `⌘K`, one can have a shortcut, which works in that app. This
needs the Accessibility permission. In an app with very many commands, reading them takes a moment the first time.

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

Save it, and it is compiled and loaded in a second or two. If you made the folder in another way, the panel asks first. If it does not compile, the last version
that did keeps running, and the panel has a row that shows the error. If it crashes, it is started again.

- **Everything a plugin can do** is in [`kit/plugin.blood`](../kit/plugin.blood): rows for what is typed, actions for `⌘K`, keywords, global hotkeys, a
  timer, what is typed in other apps, keys that are held, rows that are collected, forms, programs that keep running or give an answer, an overlay on the screen, the menu bar, typing into other apps, previews, grids, dropdowns, settings, web requests, progress bars, loaders and moving icons, themes, lists inside lists, and pages that it draws itself, such as a game. [`kit/mac.blood`](../kit/mac.blood) opens things, runs shell
  commands and uses the clipboard. [`kit/access.blood`](../kit/access.blood) and [`kit/menus.blood`](../kit/menus.blood) use the windows and menus of
  other apps. Beyond that, a plugin can call any macOS API.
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
settings, so run one at a time. Its links start with `oxyglobin-dev://`. Your own build does not update itself. [`RELEASING.md`](RELEASING.md) has the steps for a release.

## Layout

| Folder | |
|---|---|
| `app/` | The core. `list`, `keys`, `choices`, `parse`, `builder` and `plugins` do not depend on AppKit's views |
| `kit/` | What plugins are written against |
| `plugins/` | The plugins that come with the app. One can bring `files/`, and programs that its `helper/build.sh` builds, as a user's can |
| `store/` | Plugins that can be installed. `build.sh` makes a download of each in `dist/store`, and a release has them. `store.json` is what the list says |
| `examples/` | More plugins to learn from. Only their source is in the app |
| `agents/` | What AI agents get. `build.sh` adds the source of all plugins, and Blood's own skill |

`blood test` runs the tests, and `blood check` and `blood lint` the rest. `scripts/bench.sh` measures how fast and how large it all is, and
fails over the limits in `scripts/bench.json`.
