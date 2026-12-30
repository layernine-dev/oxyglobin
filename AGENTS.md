# Working on Oxyglobin

- Blood is new: read `~/.blood/default/share/skill/SKILL.md` before you write any. Always use its latest release, which
  `scripts/blood.sh` installs. Nothing may pin it. After a new release, read its `UPGRADE.md` and run `blood rewrite`.
- This repository is public. Snippets, paths, host names and other private data of anyone stay out of it, also out of tests, pictures
  and commit messages.
- The code comes from [Bloodline](https://github.com/saeedvaziry/bloodline), the remote `bloodline`. Take changes from there one by one,
  and rename what they bring. Never open issues or pull requests there: pass `-R layernine-dev/oxyglobin` to `gh`.
- `agents/` is a part of the product: the app gives it to people who make plugins. Its `AGENTS.md` has no rules for work on this
  repository.

## Every feature is a building block

What we build for the app must also be there for plugins, ours and those of users. So split a feature before you write it:

| Part | Where |
|---|---|
| What it is about: emoji, the clipboard, apps | A plugin: in `plugins/` if everyone needs it, else in `store/` |
| What it needs from the panel or the system, and no plugin can do yet | The core in `app/`, offered through `kit/plugin.blood` |
| What it computes, and others could use | A function in `kit/` |

- Name it for what it does, not for who asked first: `Reply.insert`, not `paste_emoji`.
- The core knows no plugin by name.
- Our plugins use only what users' plugins have, also for how they are built: `scripts/build.sh` does nothing for ours that
  `app/builder.blood` does not do for a user's. If one needs a trick, the API lacks something: add it there.
- Make it the smallest thing that also works for a second, different plugin. No options that nobody uses yet.
- It costs nothing to those who do not use it: new fields have a default, and new functions in `Plugin` have an empty body.
- Ask the plugin late. What only one row needs, such as a preview, is asked when that row needs it, not in `search`.

A building block is done when a plugin in `plugins/`, `store/` or `examples/` uses it, it has a test in `kit/` or `app/`, and
`agents/skills/oxyglobin-plugin/SKILL.md` explains it. If a packed struct or an operation changed, `ABI` in `kit/plugin.blood` goes up.
What users see is in `docs/GUIDE.md`. `README.md` stays small: a line for each plugin.

## After every change

1. `scripts/check.sh` is clean. On Linux it leaves out the tests with `@tag("mac")`, so a Mac has the last word. Tag each test that calls
   macOS without a stand-in, and prefer tests that do not.
2. Stop both apps, because a build under a running one has failed to sign, and both answer to the same keys:
   `pkill -x OxyglobinDev` and `pkill -x Oxyglobin`. Then run `scripts/build.sh`.
3. If that worked, `open "dist/Oxyglobin Dev.app"`. The user tries it out in person, not in a VM.

Never open a `RELEASE=1` build from `dist/`: macOS takes it for the installed app, which then loses its permissions.

The limits in `scripts/bench.json`, which `README.md` promises rounded up, are met or beaten after each change:

- `scripts/bench.sh` checks them without opening the app. Run it while nothing else compiles.
- `scripts/bench.sh --running "$(pgrep -x OxyglobinDev)"` watches the running app for a minute. For a change to timers, `tick`, pictures or
  what stays in memory, and before a release.
- Over a limit, make it faster or smaller. Only the user decides that a feature is worth a higher one: then `--update --raise`, and the
  commit says what it costs. After a real improvement, `--update` lowers the limits.
- What could get slow gets a number in `app/bench.blood`, which also checks that the answer is right.

In the report, say what users get, what plugins get, and what you could not check.

Releases: `docs/RELEASING.md`, up to its last step.
