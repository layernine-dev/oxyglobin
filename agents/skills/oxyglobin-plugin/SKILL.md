---
name: oxyglobin-plugin
description: Make, change or fix a plugin for Oxyglobin, the macOS launcher written in Blood. Use when the user wants Oxyglobin (or "my launcher") to do something new, such as a search, a command, a hotkey, a push-to-talk key, a timer, a menu bar item or a whole menu bar app, something that reacts to typed text, a form, a script whose output goes into an app, an on-screen overlay, a lookup or a theme, and when a task touches `~/.config/oxyglobin`.
---

# Oxyglobin plugins

A plugin is a small Blood package in `~/.config/oxyglobin/plugins/<name>/`. Oxyglobin compiles it to native code when a file
is saved and loads it within seconds. It runs inside the app, without a sandbox: it can call any macOS API. It can also bring files and
programs of its own. The plugins that come with the app are made the same way, so yours can do all that they do.

Blood is new and changes often. Do not write it from memory: read the `blood` skill next to this one, and
`blood guide std`. Copy the patterns in [`examples/`](examples).

## Steps

1. Read the closest example below, and `~/.config/oxyglobin/kit/plugin.blood`. It is the whole API. The other files in `kit/` are helpers.
2. Write `<name>.blood`, then its tests, and `package.blood` last. Without `package.blood` the app ignores the folder, so it
   does not compile half a plugin.
3. In `~/.config/oxyglobin`, run these until all are clean:
   ```sh
   blood check plugins/<name> && blood test plugins/<name> && blood lint plugins/<name>
   ```
4. A plugin with a new name waits until the user allows it: tell them to open Oxyglobin and pick "Allow the new plugin …?". Never write to
   `settings.json` to get around that. Later changes need no new answer.
5. If Oxyglobin is running (`pgrep -x Oxyglobin`), and the plugin is allowed, it has compiled it too. `~/Library/Caches/Oxyglobin/<name>.log`
   has the compiler's output, and a new `<name>-*.dylib` there means that it worked.
6. Tell the user what to type or press, and what you could not test.

Never edit `kit/` or the skills: the app overwrites them when it starts.

If the user only wants what one public https address says as rows, a recipe is enough, and needs no compiler: two text files in
`~/.config/oxyglobin/recipes/<name>/`, for the plugin "Recipes" of "Get Plugins". See
https://github.com/ChloeVPin/Bloodcast/blob/main/docs/recipes.md. It cannot send anything, and knows no keys.

## The files

The folder, the package and the namespace have the same name: small letters, digits and `_`, starting with a letter. Keep every
`.blood` file directly in the folder, because changes in subfolders are not noticed, except in `files/` and `helper/`.

`package.blood`:

```blood
Package {
    name: "dice"
    deps: [Dep { name: "cast", source: .Path { path: "../../kit" }, allow_ffi: true }]
    ffi: Ffi { symbols: ["plugin"] }
}
```

`dice.blood`:

```blood
namespace dice

layer Dice: cast.Plugin needs { std.sys.Random } {
    fn info() -> cast.Info {
        cast.Info { name: "Dice", commands: [cast.Item { id: "roll", title: "Roll a Die", icon: "🎲" }] }
    }

    fn run(mut me: cast.Memory, id: str, mut out: cast.Reply) {
        let random = std.sys.Random.bytes(1) ?? [0]
        out.toast = "You rolled ${random[0] % 6 + 1}"
    }
}

@export("plugin")
pub fn plugin(state: u64, op: u32, input: [u8], mut out: [u8]) -> u64 {
    provide { std.sys.Host, cast.Mac, Dice } { cast.serve(state, op, input, mut out) }
}
```

The layer's `needs` lists the services it uses. `std.sys.Host` provides all of `std.sys` (`Fs`, `Env`, `Process`, `Clock`,
`Random`), and `cast.Mac` what `kit/mac.blood` needs.

## How the app calls a plugin

| Function | When | Good to know |
|---|---|---|
| `info` | Once, at load | The commands, keyword, dropdown, settings, hotkeys, theme and `every` cannot change later |
| `start` | Once, at load | Load data here |
| `search` | Every keystroke, and when the panel opens | Holds up the panel: stay under a few milliseconds |
| `run` | An item is picked, or a hotkey is pressed | Gets only the item's `id`, so put what it needs in the `id` |
| `run_all` | Enter or an action, after the user collected rows with `⇧↩` | Only with `Info.collects`. Gets all their `id`s, in the order of the user |
| `preview` | An item with `preview: true` is selected | Once for each selection, so it may take some 20 ms |
| `actions` | `⌘K` is pressed on an item, and on each key in that menu | Quick, like `search` |
| `act` | One of those actions is picked | Gets the `id` of the item and of the action |
| `fetched` | Something from `out.fetch` arrived, or did not | Changes nothing on the screen unless `out` says so, like `tick` |
| `draw` | A canvas is open, up to 60 times a second | Stay under 5 milliseconds |
| `input` | A key or the mouse is used on that canvas | The canvas is drawn again after it |
| `tick` | Every `Info.every` seconds, also when the panel is closed | At most twice a second, unless `out.again` asks for more. Holds up the panel too |
| `holds` | A few times a second | Which keys count while held. Quick. Push nothing while there is no use for them |
| `held` | A key of `holds` goes down or up, in any app | `.Down`, then `.Up` or `.Cancel` |
| `heard` | A program of `out.start` wrote a line, or ended | Quick, because there may be many lines a second |
| `listens` | A few times a second | Whether it wants `typed`. Quick |
| `typed` | The user typed a character in another app | Runs for every key, so return within a millisecond |
| `finished` | A program of `out.jobs` ended, or took too long | Gets all of its output |
| `answered` | The user filled in the form of `out.ask`, or allowed the file of `out.unlock` | Gets one answer for each field, or the path of the file as the `id` |
| `bar` | A few times a second, and after each answer of the plugin | What it has in the menu bar now. Quick |
| `shown` | A popup below the menu bar opens | Gets its `NSView`, for views of AppKit |
| `stop` | Last: it is turned off, removed or replaced, or Oxyglobin quits | Undo what should not outlive the plugin. Quick. `out` is not there, and a crash skips it |

**Commands**
- Rows that are always there go in `Info.commands`, not in `search`. The app finds them by title and lists them in its settings, where
  the user can give each one a shortcut and an alias.
- To show something new in one, such as a progress bar, `offer` a row with the same `id` in `search`. It replaces the command.

- A link can run a command: `oxyglobin://run/<plugin>/<id>`, from Shortcuts, a script or any web page. `link` in the item says what happens then:
  - `.Select`, which is normal, only shows the row, and the user has to press Enter.
  - `.Run` runs it at once. Only for what does no harm at any time, however often: nothing that deletes, sends, types or pastes, costs money,
    or shows something private.
  - `.Never` refuses. For what cannot be undone, also if it asks again before it does it.
- A link only gets to `Info.commands`, never to a row from `search`, and `run` cannot tell that it came from one. A link can also type any text after
  the keyword, so `search` must do nothing but find rows. Its `out.fetch` then waits until the user presses Enter or types.

**Rows from `search`**
- `out.offer(query, item)` adds the item if its title matches, and scores it. `out.items.push(item)` always adds it.
- `out.offer_all(query, me.items)` does it for a list that the plugin keeps, and copies only what matches. Use it for long lists.
- `query` is empty when the panel opens, and `offer` then adds everything. Return early unless the row belongs on the
  opening screen.
- `offer` scores: 1000 for the exact title, 800 to 900 for its start, 700 to 800 for the start of another word, 600 to 700 for
  initials, less for the rest. It adds this to the item's own `score`. Items with `learn` gain up to 300 for being picked often, and up to
  600 more when the user types the same words as when they picked it before. The app does both, and the plugin needs nothing but `learn`.
- A direct answer to the query, like a sum, uses a `score` of 2000 or more, and a fallback one below 0.
- For an order of your own, such as biggest first, do not use `offer`, because it adds the points of the match. Filter with
  `title.lower().contains(…)`, set `score` yourself and `push`.
- Add at most about 100 rows. Every one is copied on each keystroke.
- `progress: .Some(0.4)` draws a bar at the right of the row, 40% full. See "Work in steps" below.
- `motion` animates the icon. `.Loader` shows a turning wheel in its place, `.Spin` turns the icon, such as `arrow.triangle.2.circlepath`, and
  `.Pulse` fades it out and in. See "A loader" below.
- `accessory: .Some(cast.Accessory { motion: .Loader })` shows a loader at the right of the row, and
  `cast.Accessory { icon: "hourglass", motion: .Pulse }` another small symbol or emoji, which may also stand still.
- `icon` is an SF Symbol name, an emoji, the full path of a file or the `https://` address of a picture. A picture file is shown small, of
  others the icon. A symbol that does not exist shows nothing. The app loads pictures from the web when their row is on the screen, and
  GIFs move. Use small ones, about 200 pixels wide.

**A grid**
- `out.columns = 4` in `search` shows the rows as a grid, with only their `icon`: large, and filling the cell if it is a picture. The title of
  the selected one is at the bottom, so still give each a good one. 8 columns suit emoji and symbols, 4 suit pictures.
- It works for the plugin's keyword, and for `out.items` after `run`. In the list for every query, rows stay rows.
- Use it when people choose by looking. Leave `columns` at 0 when they have to read, such as for messages and errors.

**A canvas**
- `out.canvas = "game"` from `run` opens a page that the plugin draws itself, instead of rows: a game, a chart, a clock, a color picker.
  `draw` fills it, and `input` gets the keys and the mouse. See "A page of your own" below.
- Use it for what rows and grids cannot show. A list on a canvas has no search, pins or shortcuts.

**A dropdown**
- `dropdown` in `info` puts a menu next to the search field while the keyword is typed, for one choice that changes the whole list: a site, a
  category. The user opens it with `⌘D`, and the app saves the choice.
- `me.dropdown` has the `id` of the picked one, the first if there was no choice yet. After a change the app calls `search` again.

**Settings**
- `about` in `info` says in a few words what the plugin is for. The settings have a page for each plugin and show it there.
- `settings` in `info` is for a choice that people make once: how long to keep something, what Enter does. The app shows it in its settings
  and in the `⌘K` menu, and saves what is picked. Do not make a settings page or file of your own.
- One without `choices` is a row that does something instead: Enter calls `run` with its `id`. Use it for a list that the plugin only
  knows when it runs: answer with `out.query`, for a list of the keyword that can be searched, or with `out.items`. `menubar.blood` does.
- `me.setting("keep")` has the `id` of the choice. Read it each time you need it, because it can change at any moment.
- It is empty if the app cannot read the user's choices. Then delete nothing.
- Choose a `normal` that suits most people, and add a setting only if people really differ. For what changes from search to search, use a
  dropdown.

**Previews**
- `preview: true` on an item adds a pane next to the list. The app calls `preview` with the `id` of the selected one, and shows
  `out.text` or the picture file `out.image`, with `out.details` under it. See "A preview" below.
- Any such row makes the list narrow and hides the subtitles. So use it in the list of a keyword, not in rows for every query.

**Actions**
- `⌘K` on a row opens a menu with Run, shortcut, alias and pin. `actions` adds what else can be done with the item, and `act` does it:
  Copy, Delete, Show in Finder. Enter stays the one thing that people want most.
- `out` in `act` works as in `run`. After a change to the list, set `out.then = .Search`.

**Collected rows**
- `collects: true` in `info` lets the user collect rows in the list of the keyword, with `⇧↩`. The app numbers them, keeps them while the
  user searches for more, and says how many there are. Use it if people want to paste, open or delete several at once.
- Enter then calls `run_all` with all the `id`s and an empty `action`, not `run`. So write both.
- An action with `for_all: true` is offered for them too, and `run_all` gets its `id` as `action`. For a single row it still goes to `act`.
- Do something sensible with any mix of rows, and say so if some cannot be done. `together.blood` pastes texts as one, and files as files.

**Pins**
- The user can pin any row with `⌘P`. There is nothing to do for it: the app puts pinned rows first, saves them, and shows them even
  if `search` no longer offers them. For that the `id` has to hold all that `run` and `preview` need.
- `me.is_pinned(id)` tells whether an item has a pin, a shortcut or an alias. Ask it before you delete what belongs to an item, as `clipboard.blood` does with its
  files. It is also true when the app cannot tell.

**Keywords**
- With `keyword: "todo"`, a query that starts with `todo ` goes only to this plugin, with the `todo ` still in it and not
  trimmed: `"todo "`, `"todo milk"`. Any other
  query goes to every plugin, so return early from those, and add a command whose `run` sets `out.query = .Some("todo ")`.
- Give that command `inside: "todo "` too, so that Tab goes into the list. It works for any item that has more items inside, such as a
  folder: `inside` is the query that lists them. On items without it, Tab goes to the next row.
- Use one when the plugin has a list of its own or takes free text.

**After `run` and `act`**
- The panel hides. Set `out.then` for something else: `.Stay`, `.Search` (stay and refresh the rows), `.Toggle`, `.Reload`, `.Update` (look for a new version of Oxyglobin), `.Quit`.
- `out.query` changes the search text, and `out.items` replaces the rows, for a menu or an "are you sure". Either one keeps the
  panel open, and `out.then` is ignored.
- Both open a page, and Esc goes back one page at a time: from the rows of `out.items` to the list, and from there to what was typed before.
  There is nothing to do for it, so add no "Back" row. Rows with the same `id`s as the ones shown, and rows from `tick`, update the page
  that is open. A query with the keyword of the list that is open, or that the user came from, goes to that list.
- If the user closes the panel with the shortcut or a click elsewhere, and soon opens it again, it is on the same page, and `search` runs
  again. After something that closes the panel itself, such as `.Hide` or `out.paste`, it starts with an empty search.
- `out.insert = "…"` closes the panel and types the text into the app in front, where the cursor is. The clipboard stays as it is. From
  `tick`, `fetched`, `held` and `heard`, while the panel is open, it goes into the search field instead (on a canvas it is
  copied): nobody picked a row. Keep it
  short, such as an emoji or an address. The user has to allow it once under Accessibility, and until then the app copies the text and says
  so. Do not type with `cast.shell` and `osascript`.
- `out.paste = true` closes the panel and pastes what is on the clipboard into the app in front. Put it there first with `cast.copy`,
  `cast.copy_image` or `cast.copy_file`. Use it for pictures, files and long texts. It needs the same permission, and without it the app
  says that it is only copied, so set no `out.toast` for that.
- `out.place` can do more than these two, and gives the clipboard back. See "Putting something where the cursor is".
- `out.ask = .Some(cast.Form { id: "new", title: "New Order", fields: [cast.Field { title: "Name" }, cast.Field { title: "Size", choices: ["S", "L"] }] })`
  asks for one field after the other in the panel, and opens it if needed. `answered` gets the answers. If the user leaves, nothing comes.
- `out.unlock = path` is for a file that macOS protects, such as one in `~/Library/Group Containers`. The user confirms it once in an Open
  panel, and `answered` gets the path. After that every plugin can use this file, also after a restart. Works from `run`, `act` and
  `answered`. Try to read the file first, and offer a row for this only if that fails.
- `out.toast` is a short message. It works with all of these.

**Putting something where the cursor is**
- `out.place = .Some(cast.Placing { content: .Text(text) })` types a short text and pastes a long one. `.Picture(path)` and
  `.File(path)` paste those. `.Rich { html, text }` is for tables, lists and bold text, with `text` for apps that take only that. After that the clipboard has again what it had before, and no clipboard history keeps what was placed.
- `erase` deletes that many characters before the cursor first, `back` moves the cursor back after it, and `is_private` is for passwords.
  `way: .Paste` is for apps that lose typed keys, such as the window of another computer. `cast.front_app()` says which app it is.
- If it comes later than what the user did, such as after a job, set `out.mark = "a"` right away and `at: "a"` in the `Placing`. If the
  user has typed, clicked or changed the app since then, or is in a password field now, the app inserts nothing and says so. Without a mark it could end up anywhere.
- `out.insert` is for a plain short text, and `out.paste` for what should stay on the clipboard.

**What is typed in other apps**
- While `listens` is true, `typed` gets `what.text`, the end of what is before the cursor, and `what.app`. Look at its end:
  `what.text.ends_with(":date")`. The app keeps no more than 200 characters, in memory only, and nothing from password fields.
- Needs the user's permission, which the app asks for as soon as `listens` is true. So say true only if there is something to look for.
- Never write what is typed to a file or send it anywhere.

**Jobs**
- `out.jobs.push(cast.Job { id: "sum", path: "/bin/sh", arguments: ["-c", "expr \"$$a\" + 1"], variables: [cast.Variable { name: "a", value }] })`
  runs a program to its end, and `finished` gets its output. Nothing waits for it. Give what the user typed as a variable or as an
  argument of its own, never as a part of a shell command.
- It is stopped after `seconds`, 10 if you say nothing. `got.is_ok()` is false then, and `got.ending` says why. Tell the user.
- From `search` too, for a list that a program finds: `mdfind`, `gh`, `brew`. Such a job starts when the user stops typing, and the app shows
  "Loading…". Ask for it in each `search` until you have the answer, with an `id` that says what was asked. One that a later search does not ask for
  is stopped. In `finished`, compare the `id` with what is wanted now, keep the answer in `me`, and set `out.then = .Search`. `files.blood` does this.
- For more than half a second, show that it works: an overlay with `out.wheel(label, turned)` in `draw`, and `cast.wheel_width(label)` wide.
  `snippets.blood` does all of this.

**After `tick`**
- Nothing changes unless `out` says so. Set `out.then = .Search` when there is something new to show.
- `out.again = 0.03` asks for one more `tick` that many seconds later, also from `run` and `search`, and also if `every` is 0.
- From `search`, it is for a list that takes long to get inside the plugin: start there, do a few milliseconds of it in each `tick`, and set
  `out.then = .Search` when it is done. `commands.blood` reads menus this way. Ask only once, and not again while it goes on.

**Hotkeys**
- The user can give any row a shortcut or an alias (`⌘K` on the row). So add a hotkey only if the user asks for one, and tell them
  about `⌘K` otherwise. This works because `run` gets only the `id`: keep the `id` of a row the same from day to day.
- `cast.Hotkey { keys: "alt+shift+v", id: "open" }` calls `run` with that `id`, in any app. Modifiers are `cmd`, `shift`, `alt` and
  `ctrl`, and at least one is needed. Keys are named as on a US keyboard: `space`, `return`, `tab`, `delete`, letters, digits.
- Give it the `id` of a command, so that the settings can show it. The user can change the keys there.
- One that another app has taken does nothing, without an error. `alt+space` opens Oxyglobin.

**Held keys** (push-to-talk)
- `holds` pushes `cast.Hold { keys: "fn", id: "talk" }`. Keys are `fn`, `alt`, `leftalt`, `rightalt`, `rightcmd` and `rightctrl`. For
  keys with a name or with modifiers, use a hotkey.
- `held` gets `.Down`, then `.Up`. It gets `.Cancel` instead if another key was pressed with it: the user meant a shortcut, so throw away
  what you started.
- The user has to allow Oxyglobin under Accessibility. The app asks as soon as `holds` pushes something, so push only once the plugin is
  set up, and let a setting turn it off.
- A double tap or a long press is yours to work out, with `std.sys.Clock`.

**Programs that keep running**
- `out.start.push(cast.Program { id: "tail", path: "/usr/bin/tail", arguments: ["-F", file] })` starts one, `out.send` writes a line to it,
  `out.stop` ends it. Each line that it writes comes to `heard`. So does `.Ended`, also if it could not start, but not after `stop`.
- They work from `run`, `act`, `tick`, `fetched`, `input`, `held` and `heard`, not from `search`. Starting one that runs already does
  nothing, so start and send together whenever you need it.
- Use it for work that goes on, or that would hold up the app. For a command that ends by itself, use a job, or `cast.shell` if nobody needs its output.
- It is stopped when the plugin is reloaded and when Oxyglobin quits, and its input ends. It should quit then.

**Files and programs of its own**
- What is in the plugin's `files/` folder, such as sounds or pictures, is in `me.folder` when it runs: `"${me.folder}/done.wav"`.
- `helper/build.sh` builds programs, in any language: what needs a C or Swift library, or must not hold up the app. Oxyglobin runs it
  with `bash` each time it builds the plugin. `$1` is the folder to put the programs in, which becomes `me.folder`. `$2` is a folder that
  stays from one build to the next, for downloads and what takes long to compile. Its output is in the plugin's log, and if it fails, so
  does the plugin.
  ```sh
  set -e
  xcrun clang -O2 "$(dirname "$0")/tick.c" -o "$1/tick"
  ```
- Start one with `cast.Program { id: "tick", path: "${me.folder}/tick" }`, as above.
- The Mac has the Xcode command line tools: `xcrun clang` and `xcrun swiftc`. For anything else, such as `cmake`, check in the script and
  say how to get it.
- A program runs as a part of Oxyglobin, so macOS asks the user to give Oxyglobin what it needs, such as the microphone.
- `me.folder` is made again with each build, so write nothing there: `cast.data_folder` is for that. It is empty in tests.

**The overlay**
- `out.overlay = .Show { id: "o", width: 140.0, height: 32.0 }` shows a small canvas at the bottom of the screen, on top of every app,
  without taking the keyboard. `draw` fills it, on glass. `.Hide` takes it away. There is one for each plugin.
- Each `.Show` draws it again. With `out.moves` in `draw` it moves by itself.
- Esc comes to `input` as `.KeyDown("escape")`, if Oxyglobin is allowed under Accessibility. It takes no clicks.

**The menu bar**
- `bar` pushes `cast.BarItem { id: "tea", icon: "timer", title: "4:59" }` for as long as it should be there. A picture of your own from
  `files/` whose name ends with `Template.png` gets the color of the menu bar. An SF Symbol
  takes a `color: "#F32236"`. To change or remove it, push
  something else the next time. With `width: 40.0`, `draw` fills it instead, with the `id` of the item: a chart, two lines, an animation.
- A click calls `run` with its `id`, and a right click shows its `actions` as a menu, which end in `act`. Give a command the same `id`, and
  its shortcut does the same as a click.
- `run` can answer with anything. `out.popup = .Menu("tea")` shows those `actions` as a menu, for a plain menu bar app.
  `out.popup = .Open { id: "main", under: "tea", width: 300.0, height: 200.0 }` opens a canvas below the item, for `draw` and `input`.
  The same `id` again changes its size, another one is another page, and `.Close` closes it. So do Esc and a click elsewhere.
- See "A menu bar app" below for which one to choose.

**Memory**
- A plugin remembers only `me.items` (rows), `me.vars` (text by name) and what it gave to `me.keep(name, value)`, which takes any type with
  `@derive(bind.Pack)`. `me.kept<Game>(name)` gets it back. All of it is gone after a reload, a crash or a save of the source. Keep what
  matters in a file.

**Replacing one of ours**
- A plugin with the same name as one that comes with the app, or that the user installed with "Get Plugins", replaces it. Start from its
  source in `examples/`, and delete the folder to go back.
- `look` holds the theme.

**Compiled plugins**
- `cast.installed_folder()` has the plugins of "Get Plugins", which need no source and no Blood. Oxyglobin only loads those that are in its own
  signed list, with exactly the files that the list names. So do not put anything there, and do not write to `me.folder`: a plugin that
  changed is taken away and downloaded again.
- A plugin of the user is always its source, in `~/.config/oxyglobin/plugins`. One that makes others for the user, as "New Plugin" does, sets
  `out.made = name` in the same `run`, and the new one needs no question.

## Examples

| Read | For |
|---|---|
| [`system.blood`](examples/system.blood) | A list of commands, and a second Enter before something that cannot be undone |
| [`web.blood`](examples/web.blood) | Opening links, and answers that depend on the query |
| [`todo.blood`](examples/todo.blood) | Data in a JSON file, and an action |
| [`define.blood`](examples/define.blood) | A web request with a loader, and reading JSON |
| [`timer.blood`](examples/timer.blood) | `tick`, time, rows that change while the panel is open, an icon that pulses at the right, and text with a menu in the menu bar |
| [`clipboard.blood`](examples/clipboard.blood) | A keyword, a hotkey, previews, pins, pictures, pasting into the app in front and watching something in the background |
| [`reading.blood`](examples/reading.blood) | A program of its own in Swift, which runs as a job for one picture after the other. The program is in `clipboard-helper/` |
| [`together.blood`](examples/together.blood) | Another part of it: what Enter does with rows that were collected |
| [`history.blood`](examples/history.blood) | The other half of it: a setting, and keeping a list on disk for some days |
| [`snippets.blood`](examples/snippets.blood) | What is typed in other apps, putting texts and files there, jobs with a wheel, and a form. `running.blood` has most of it, `matching.blood` finds the triggers, and `book.blood` reads TOML files |
| [`emoji.blood`](examples/emoji.blood) | A long fixed list with a search of its own, in a grid, a dropdown, and typing into the app in front. The list is in `names.blood`: 90 KB, do not read all of it |
| [`apps.blood`](examples/apps.blood) | Listing files, with their icons |
| [`files.blood`](examples/files.blood) | A search that a program does, as a job of `search`, and pasting a file into the app in front. `finding.blood` has the ranking |
| [`windows.blood`](examples/windows.blood) | Moving the windows of other apps. `desk.blood` talks to macOS, and `layout.blood` only computes, so it can be tested |
| [`commands.blood`](examples/commands.blood) | Reading the menus of the app in front in small steps, and picking from them |
| [`menubar.blood`](examples/menubar.blood) | Undoing its work in `stop`, a file that macOS protects, and a setting with a list of its own. `switches.blood` changes the settings of another program, and `menus.blood` clicks icons in the menu bar |
| [`sketch.blood`](examples/sketch.blood) | A canvas that stands still, the mouse, and keeping a value between calls |
| [`load.blood`](examples/load.blood) | A drawn item in the menu bar, and a chart below it with the mouse and scrolling |
| [`scratch.blood`](examples/scratch.blood) | A view of AppKit in a popup of the menu bar: a text that can be edited |
| [`awake.blood`](examples/awake.blood) | A popup of the menu bar with buttons, a program that runs until it is stopped, and reading `2h` and `until 18:00`. `popup.blood` draws |
| [`timers.blood`](examples/timers.blood) | Things that are due later, kept in a file, with a sound. `phrases.blood` understands what people type |
| [`processes.blood`](examples/processes.blood) | Output of shell commands as rows, and a job that checks before it ends something |
| [`sound.blood`](examples/sound.blood) | A C API of macOS, behind a service that tests replace. `devices.blood` talks to CoreAudio |
| [`recipes.blood`](examples/recipes.blood) | Lists inside lists, a program in Blood that may take long, and installing files from the web |
| [`look.blood`](examples/look.blood) | The theme |
| [`manage.blood`](examples/manage.blood) | Writing files, a progress bar with an icon that spins, and controlling the app. `store.blood` installs other plugins |

`*_tests.blood` next to them shows how to test each kind.

## Recipes

**Open, run, copy** (`kit/mac.blood`): `cast.open(path_or_url)`, `cast.shell(command)`, `cast.copy(text)`, `cast.clipboard()`,
`cast.copy_image(path)`, `cast.clipboard_image()`, `cast.clipboard_to_pass_on()` (also private text, never keep or show it), `cast.clean_link(text)` (without tracking parameters), `cast.copy_file(path)` (pastes as a file, and a GIF keeps moving), `cast.copy_files(paths)`, `cast.clipboard_files()`, `cast.front_app()`, `cast.full_path("~/x")`.
`cast.is_put_back()` is true while the clipboard only has back what it had before a `Placing`. `cast.write_private(path, bytes)` (`kit/files.blood`) saves a file that only the user can read.
`cast.has_secret(text)` (`kit/secrets.blood`) finds API keys, tokens and private keys. Ask it before you save or send what the user copied or
typed. It knows no passwords. Never show or log what it found.
`shell` does not wait and gives no output. AppleScript works through it: `osascript -e …`.

**Windows and menus of other apps** (`kit/access.blood`, `kit/menus.blood`). Add `cast.Access` to `needs` and `provide`. The user has to allow it, so ask
`cast.may_use_apps(true)` in `run` first: if it is false, macOS shows them where, and you say so. In `search`, give it `false`, and offer a row.

```blood
let app = cast.app_element(cast.front_process()) // The app in front, also while the panel is open.
let window = cast.element_in(app, "AXFocusedWindow") ?? return
let area = cast.area_of(window) ?? return // From the top left of the main display. `NSScreen` counts from the bottom.
cast.set_position(window, area.x + 20.0, area.y)
```

- Everything is an element: `cast.text_in(element, "AXTitle")`, `cast.is_set(element, "AXEnabled")`, `cast.children_of(element)`, `cast.press(element)`.
  An element is gone after the call. `cast.keep_element` keeps it until `cast.Mac.release`.
- Each question goes to the other app, and holds up the panel until it answers. Ask for little, and never in every `search`.
- `cast.read_menus(cast.menus_of(app), 1, true)` starts to read its menus, without the Apple menu. Call `reading.go_on(0.008)` in each `tick`
  until `reading.is_done()`. `cast.pick_entry` picks one. Do that in a `tick` 0.15 seconds after `run`, when the panel is gone.
- Put this behind a service of your own, as `desk.blood` does, so that tests can have another one.

**The output of a quick command.** This waits, so use it in `run`, or in `search` only if it takes milliseconds:

```blood
fn output(program: str, arguments: Vec<str>) -> Option<str> needs { std.sys.Process } {
    let command = std.sys.command(program)
    for argument in arguments { std.sys.arg(mut command, argument) }
    std.sys.timeout(mut command, 2_000_000_000) // Nanoseconds.
    let done = std.sys.Process.run_status(command) ?? return .None
    if done.status == .Code(0) { .Some(done.stdout.trim().clone()) } else { .None }
}
```

The app does not have the `PATH` of a terminal. Use full paths, such as `/opt/homebrew/bin/gh`.

**A list that takes 10 to 50 ms to get**, such as the output of `ps`: keep it in `me.items` with the time from
`std.sys.Clock.now()` (nanoseconds) in `me.vars`, and get it again in `search` only when it is older than a few seconds.

**Something from the web.** Ask for it with `out.fetch`, and `fetched` gets the answer. The panel does not wait, and shows "Loading…":

```blood
fn search(mut me: cast.Memory, query: str, mut out: cast.Reply) {
    if !query.starts_with("dice ") { return }
    let word = query[5..].trim()
    if (me.vars.lookup("shown") ?? "") == word {
        out.items = me.items.clone()
        return
    }
    let url = "https://example.com/search?q="
    std.enc.push_percent(mut url, word, .Component)
    out.fetch.push(cast.Fetch { id: word.clone(), url })
}

fn fetched(mut me: cast.Memory, id: str, got: cast.Fetched, mut out: cast.Reply) {
    me.items = [cast.Item { id: "answer", title: got.text() ?? "No answer (${got.status})" }]
    me.vars.insert("shown", id.clone()) // Also after a failure, or it asks again and again.
    out.then = .Search
}
```

- Only `https://`, and only GET. For anything else, use `curl` as under "Slow work".
- A fetch from `search` starts when the user stops typing, and only the last search counts. Ask in `search` every time until you have it: the
  app does not fetch the same `id` twice at once. From `run`, `act`, `tick` and `fetched` it starts at once.
- Answers can come late and in any order. Compare `id` with what is wanted now.
- `got.status` is 0 if there was no connection. `got.text()` is `.None` unless the status is 200. It reads a file, so add `std.sys.Fs` to the layer's `needs`. The file `got.file` is gone when
  `fetched` returns, so copy it if you need it.
- What is typed goes to that site. So fetch only for a keyword, never for every query, and tell the user.

**Other slow work** (big folders, slow commands): never wait for it. `run` starts it with `cast.shell` into a file, and `tick` reads the
file when it is there.

**Work in steps, with a progress bar.** Anything the user waits for shows one. `run` sets the work up, each `tick` does a
little, and `search` shows how far it is:

```blood
fn run(mut me: cast.Memory, id: str, mut out: cast.Reply) {
    me.vars.insert("done", "0")
    out.query = .Some("dice ") // Back to the rows, one of which now has a bar.
    out.again = 0.03
}

fn tick(mut me: cast.Memory, mut out: cast.Reply) {
    let done = std.num.parse_u64(me.vars.lookup("done") ?? "") ?? return
    // Do one small step here, a few milliseconds at most.
    if done + 1 < 100 {
        me.vars.insert("done", "${done + 1}")
        out.again = 0.03
    } else {
        me.vars.remove("done")
        out.toast = "Finished"
    }
    out.then = .Search
}
```

In `search`, set `progress: .Some(done.to_f64() / 100.0)` on the row, and keep its `id` the same so that it stays selected.
`manage.blood` installs files this way. For a download, `tick` can compare the size of the file so far with the whole.

**A loader**, for work that takes an unknown time. If you know how far it is, use `progress`:

```blood
let row = cast.Item { id: "sync", title: "Sync Notes", icon: "note.text" }
if me.vars.contains("syncing") { row.motion = .Loader } // In place of the icon, which comes back by itself.
out.items.push(row)
```

- The app moves it. Do not ask for `out.again` or a short `every` for that.
- It goes on until `search` gives the row without it. So when the work ends or fails, forget it in `me` and set `out.then = .Search`.
- Use `.Loader` in place of the icon when the row is about the work, and an `accessory` when the icon should stay.
- Move only what is going on now, and few rows at once. In a grid there is no `accessory`, and pictures do not spin or pulse.
- `define.blood` shows one until the answer from the web is here.

**Actions in the `⌘K` menu**, here for the one `id` "roll":

```blood
fn actions(mut me: cast.Memory, id: str, mut out: Vec<cast.Action>) {
    out.push(cast.Action { id: "copy", title: "Copy a Roll", icon: "doc.on.doc" })
}

fn act(mut me: cast.Memory, id: str, action: str, mut out: cast.Reply) {
    out.toast = "Did $action with $id"
}
```

For one that is needed often, add `keys: "shift+cmd+c"`. They work while the row is selected, and the menu shows them. They need `cmd`. Leave
what the panel and its search field use alone: `cmd` with `k`, `p`, `d`, `,`, a digit, `a`, `c`, `v`, `x` or `z`.

**A page of your own.** `run` opens a canvas, `draw` fills it from the back to the front, and `input` changes what is on it:

```blood
@derive(bind.Pack)
pub struct Ball { x: f64 = 40.0, speed: f64 = 120.0 }

fn run(mut me: cast.Memory, id: str, mut out: cast.Reply) { out.canvas = "ball" }

fn draw(mut me: cast.Memory, id: str, mut out: cast.Canvas) {
    let ball = me.kept<Ball>("ball") ?? Ball {}
    ball.x += ball.speed * std.num.min(out.passed, 0.05)
    if ball.x > out.width { ball.x = 0.0 }
    out.oval(cast.Area { x: ball.x, y: out.height / 2.0, width: 30.0, height: 30.0 }, "#E5484D")
    out.text("Space makes it faster", cast.Spot { x: out.width / 2.0, y: 20.0 }, 15.0, .Center, "")
    out.moves = true
    me.keep("ball", ball)
}

fn input(mut me: cast.Memory, id: str, event: cast.Input, mut out: cast.Reply) {
    let ball = me.kept<Ball>("ball") ?? Ball {}
    if event is .KeyDown(key) && key == "space" { ball.speed += 60.0 }
    me.keep("ball", ball)
}
```

- `kit/canvas.blood` has the shapes: `rect`, `oval`, `polygon`, `line`, `text` and `icon`, which is an SF Symbol, an emoji or a picture file. Points count
  from the top left. Use `out.width` and `out.height`, because the size depends on the theme.
- Colors are `"#RRGGBB"` or `"#RRGGBBAA"`. An empty one is the color of text. The panel shows through where nothing is drawn, so use it for
  text there, or fill the whole canvas first.
- `out.moves = true` draws again at once. Leave it out when nothing moves. The canvas is still drawn again after an input, and after
  `out.then = .Search` from `tick`.
- Move things by `out.passed`, the seconds since the last `draw`, never by a fixed step. Limit it as above, because it can be long after a
  time without `moves`.
- `.MouseMove` comes while the mouse is over the canvas, and once with a place outside when it leaves. `.Scroll` is in points. End a `match` on
  the event with `_ => {}`, because there may be more kinds later.
- Keys are named as in a hotkey: `"left"`, `"space"`, `"a"`. A held key comes once, so remember it from `.KeyDown` to `.KeyUp`. Esc always goes
  back, and `⌘` and the other modifiers do not come. Say on the canvas what the keys do.
- The canvas closes when the panel does, without a word to the plugin, and a held key then never goes up. If the panel opens again soon, the
  canvas is back without a `run`. Either way `out.passed` is 0.0 in the first `draw`. So forget held keys there, and let a game wait until
  the player is ready.
- From `input`, `out` works as in `tick`: `out.then = .Hide` closes the panel, `out.query = .Some("")` goes to the rows.
- For anything else, such as a gradient, call AppKit in `draw`. It draws on the canvas too, under the shapes.
- Test `draw` with `cast.Canvas { width: 680.0, height: 436.0, passed: 0.016 }` and look at `out.shapes`. Keep the rules of a game in functions
  that do not draw, and test those.

**A menu bar app.** Take the first of these that can do it:

| What it shows | How |
|---|---|
| Text or an icon, with a menu | `bar`, `actions`, and `out.popup = .Menu(…)` from `run`. See `timer.blood` |
| Something drawn, such as a chart | `width` on the item, and `out.popup = .Open { … }`. See `load.blood` |
| Text fields, a web page, any view of AppKit | The same popup, and `shown` adds the view to it. See `scratch.blood` |
| A whole app, such as one in SwiftUI | A program of its own, which puts its own item in the menu bar. See below |

A program can be any app in any language, also a finished one with its own windows, packages and threads. `helper/build.sh` builds it, and
`tick` keeps it running:

```blood
fn info() -> cast.Info { cast.Info { name: "Cups", every: 1.0 } }

/// Starts it when the plugin is loaded, and again if it quits. Does nothing while it runs.
fn tick(mut me: cast.Memory, mut out: cast.Reply) { out.start.push(cast.Program { id: "app", path: "${me.folder}/cups" }) }
```

```sh
set -e
xcrun swiftc -O -parse-as-library "$(dirname "$0")/main.swift" -o "$1/cups"
```

```swift
import SwiftUI

@main struct Cups: App {
    @State private var cups = 0
    init() {
        // Oxyglobin is gone, so nobody writes to us any more.
        FileHandle.standardInput.readabilityHandler = { if $0.availableData.isEmpty { exit(0) } }
    }
    var body: some Scene {
        MenuBarExtra("Cups", systemImage: "cup.and.saucer") { Button("One More") { cups += 1 }.padding() }
            .menuBarExtraStyle(.window)
    }
}
```

- The line about `standardInput` is needed in every such program, or it stays when Oxyglobin quits.
- For an app that is a package or needs a bundle, have `helper/build.sh` build in `$2`, copy `My.app` to `$1`, and start
  `"${me.folder}/My.app/Contents/MacOS/My"`. The plugin's folder is copied before it is built, so its source has to be in there too, or in a
  place that the script gets it from.
- Give the plugin commands as well: `run` tells the program what to do with `out.send`, and its lines come to `heard`.
- For a view of your own in a popup, it is yours: make it once, keep a reference to it (`objc_retain`), and store its address with
  `me.keep`. The controls in it do not call the plugin, so look at them in `tick`.

**A setting.** This goes in `Info`, and `me.setting("sides")` is then `"6"` or `"20"`:

```blood
settings: [
    cast.Setting {
        id: "sides",
        title: "Sides",
        choices: [cast.DropdownItem { id: "6", title: "6 Sides" }, cast.DropdownItem { id: "20", title: "20 Sides" }],
    }
],
```

**A search by more than the title.** `cast.score_words(query, title, "other words in small letters")` finds "Party popper" for `tada`. The
words can be typed in any order. `.None` is no match, and otherwise it is the item's `score`.

**Files, times and sizes.** `cast.data_folder("<name>")` is where a plugin keeps its files. `cast.seconds()` is the time now,
`kit/times.blood` reads and shows times: `cast.read_span("1h 30m tea")` has the seconds and the rest, `cast.read_clock("3pm tea")` the minutes after
midnight, both in English and German and for small letters. `cast.next_clock(minutes, cast.seconds())` is when that comes next,
`cast.show_clock(seconds)` gives "18:05", `cast.show_span(seconds)` "1 h 30 min" and `cast.show_countdown(seconds)` "4:59".

`cast.changes_of(text)` (`kit/changes.blood`) has all other ways to write a text, each with a title: JSON, capitals, `snake_case`, sorted lines,
Base64, and for a color Hex, RGB and HSL. `cast.read_color("#e5484d")` has red, green and blue.

`cast.ago(seconds)` gives "2 min ago", and `cast.file_size(bytes)` "269 KB".

**Numbers that the user types.** `cast.read_number("5,5")` is 5.5. It reads English and German: `1,200.50`, `1.200,50`, and `1,200` as 1200. It is
`.None` for anything else, also for a sign. `cast.show_number(value, 2)` writes one with up to 2 decimals, without zeros at the end.

**Something from the web that changes slowly**, such as exchange rates: ask for all of it, so that nothing typed is sent, and keep it in
`cast.data_folder`. Show what is there while new data is on its way, and wait a while after a failure. `money.blood` and `calc.blood` in `calc` do this.

**A preview.** `search` sets `preview: true` on its items, and this fills the pane:

```blood
fn preview(mut me: cast.Memory, id: str, mut out: cast.Preview) {
    out.text = "All about $id"
    out.details.push(cast.Detail { label: "Length", value: "${id.len()}" })
}
```

**A macOS API that the kit does not have.** Declare it, and add each selector, class and C function to `symbols` in `package.blood`:

```blood
pub extern service Front {
    @objc("frontmostApplication") fn front_app(workspace: cast.Id) -> Option<cast.Id>;
    @objc("localizedName") fn name(app: cast.Id) -> Option<cast.Id>;
}
```

```blood
ffi: Ffi { symbols: ["plugin", "frontmostApplication", "localizedName"] }
```

Then add `Front` to the layer's `needs` and to `provide`. Plugins run on the main thread, so AppKit is safe to use. More in
`blood guide ffi`.

**Another Blood package**, such as `regex`: run `blood pkg add regex` in the plugin's folder.

## Tests

Call the plugin the way the app does. `std.sys.MemFs` keeps files in memory, so a test never touches the user's:

```blood
namespace dice

test "rolls" {
    provide { std.sys.Host, Dice } {
        let me = cast.Memory {}
        let rolled = cast.Reply {}
        cast.Plugin.run(mut me, cast.Plugin.info().commands[0].id, mut rolled)
        assert rolled.toast.starts_with("You rolled ")
    }
}
```

Put the reading of a command's output in a function of its own that takes text, and test that with a sample, as
`define_tests.blood` does.

Tests must not change the user's Mac: no `cast.shell`, `cast.open` or `cast.copy` with a real effect.

## Compiler errors you are likely to meet

| Error | Fix |
|---|---|
| `convention_mismatch … by move, but this argument is view` | Store a copy: `me.vars.insert(KEY.clone(), text.clone())` |
| `view_escapes: borrowed view` | `.clone()` the part of a text before you split or return it |
| `expected braced item body` at `needs` | `needs { … }` comes before `fails { … }` |
| `unhandled_failure` | `?? fallback`, or `try { … } catch { … }` |
| `duplicate_definition` in a test | A test cannot have the name of a function |

## Rules

- **Quote.** Anything typed, copied or downloaded goes through `cast.quote(text)` before it is in a `cast.shell` command, and
  through `std.enc.push_percent(mut url, text, .Component)` before it is in a link.
- **Confirm.** Deleting, sending, buying and quitting take a second Enter, as in `system.blood`, unless the user
  asked for one.
- **Keep secrets out.** No keys or passwords in the source, in an `id` with `learn` (it is saved to disk, with what was typed) or in a toast. Read them
  from the Keychain: `/usr/bin/security find-generic-password -s <service> -w`. A free key that the user pastes in can also be in a file saved
  with `cast.write_private`.
- **Never lose data.** If a file exists but cannot be read, say so and do not save over it. Save with `std.sys.Fs.write_atomic`.
- **Say what failed.** A short toast, such as "Could not save the task".

### Markdown, and a picture of a table or a text

`kit/PagePicture.swift` makes a PNG of HTML: `try await PagePicture.png(of: "<table>…</table>")`, or with `isDark: true`. Compile
`"$here/../../../kit/PagePicture.swift"` with your helper, where `here="$(dirname "$0")"`. It has a style of its own, runs no scripts and
loads nothing from the web. `kit/MarkdownPage.swift` makes that HTML from Markdown: `try MarkdownPage.html(of: text)`. For a `Placing` with
`.Rich { html, text }`, add `isInline: true`. Run the helper as a `cast.Job` with an `out.mark`, and put in what it made with a `Placing` from
`finished`. `markdown.blood` and `clip.swift` of `clipboard` do all of this.

### Linked rectangles in a Swift helper

Compile `"$here/../../../kit/WindowLayout.swift"` with your helper, where `here="$(dirname "$0")"`.
See `store/magnets/helper/`. Use `WindowLayout.window(id)` for a leaf and
`.split(across: true, fraction: 0.6, left, right)` for a left/right pair. Pass false for top/bottom.
`frames(in:gap:sizes:)` takes a bounding rectangle, gap and minimum sizes by integer ID in points,
and returns nil if the layout cannot fit. Coordinates start at the top left. Use `replacing(_:with:)`
to subdivide or remove a leaf, and `resized(_:from:to:in:gap:)` to propagate a changed edge.
Use `tree.arrangements` to list presets for the leaf count and `tree.arranged(style)` to build a new tree
in the same leaf order. Two leaves support `.columns` and `.rows`, larger groups support `.columns`,
`.mainStack` and `.bento`. Compare with `sameSplits(as:)` to ignore divider ratios. Check the new frames
against the available rectangle and actual minimum sizes before moving windows.
Use `JoinEdge.accommodating` to expand outside seams within display bounds. For floating windows
or whole groups, pass a home frame, minimum, optional content extent and manual flag to `FloatingUnit`.
Use `focused(on:margin:strip:)` on the front unit and `reachable(behind:on:strip:)` in stacking order
on the others. Pass the already placed rectangles as covers. The layout itself never reads or moves a window.
For elastic motion, call `WindowFollower.advance(toward:seconds:)` once per display frame with the target displacement and elapsed seconds. It returns true at rest. Use `JoinEdge.tension(_:from:gap:)` to measure separation beyond the resting gap and `WindowFollower.neck(at:)` for the strand half-width in points.
