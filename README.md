<h1 align="center">Oxyglobin</h1>

<p align="center">A fast macOS launcher, paste history and text expander where everything is a plugin, written in
<a href="https://github.com/anomalyco/blood">Blood</a>.</p>

It needs an Apple silicon Mac with macOS 15 or newer. Press `⌥Space` to open it: it finds apps, calculates, searches the web and
keeps what you copied. To add something else, describe it to your AI agent:

```sh
cd ~/.config/oxyglobin && claude "a plugin that lists my open pull requests"
```

See the [guide](docs/GUIDE.md) for shortcuts, settings, writing plugins and building the app.

It stays fast and small. These limits are met or beaten after every change, on a Mac with an A18 Pro:

| | Limit |
|---|---|
| Finding everything for a key you typed, with all plugins | 78 µs |
| Searching a full clipboard history: 1000 items, 4 MB of text | 1.4 ms |
| Memory at rest | 63 MB |
| Processor at rest | 0.4 % |
| Size of the app | 15 MB |

Oxyglobin is built on [Bloodline](https://github.com/saeedvaziry/bloodline) by Saeed Vaziry, which made the panel, the plugin loader and
most of the kit. Both have the [MIT](LICENSE) license.
