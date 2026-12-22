![Sipmeter in the dark and light menu bar popover](docs/hero.png)

# Sipmeter

A small Mac menu bar app that shows how much of each AI plan you have left, when it resets, and whether it will last at your current pace.

One click, one glance. No costs, no token counts, no account to create.

| Service | What you see | Where the login comes from |
|---|---|---|
| Claude | 5 hours, week | Claude Code's login in your Keychain |
| Codex | 5 hours, week | `~/.codex/auth.json` |
| Cursor | Month | The Cursor app |
| Antigravity | 5 hours, week | The `agy` command line tool |
| OpenCode Go | 5 hours, week, month | OpenCode's login, or `OPENCODE_API_KEY` |
| Kie.ai | Credit balance | `KIE_API_KEY` |

Services you do not use stay hidden.

## Install with your coding agent

Paste this into Claude Code, Codex, Cursor or any other agent on your Mac:

```text
Install Sipmeter on this Mac from https://github.com/withdario/sipmeter.
Clone it, read AGENTS.md and follow the install steps there.
```

## Install by hand

You need macOS 15 or newer and Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/withdario/sipmeter.git
cd sipmeter
./install.sh
```

A gauge icon appears in the menu bar. macOS may ask once whether a login may be read from your Keychain: choose **Always Allow**.

To remove it: `./install.sh --uninstall`

### Keys for OpenCode Go and Kie.ai

Kie.ai has no login on the Mac, so it needs an API key. OpenCode Go only needs one if you are not signed in to OpenCode. Put them in `~/.config/sipmeter/keys.env`:

```sh
KIE_API_KEY=your-key
OPENCODE_API_KEY=your-key
```

## Dark and light

<p>
  <img src="docs/sipmeter-dark.png" width="340" alt="Sipmeter in dark mode with six services">
  <img src="docs/sipmeter-light.png" width="340" alt="Sipmeter in light mode with six services">
</p>

The pictures show sample numbers.

## Privacy

- Sipmeter talks only to the services themselves. There is no server in between, no analytics and no log.
- It uses the logins that are already on your Mac. When a Claude or Codex login has expired, Sipmeter refreshes it and saves it back to the same place, so those tools keep working.
- Most of these usage addresses are not official, documented APIs. A provider can change them at any time, and then that card stops working until it is updated.

## Add another service

1. Add a case with title, colour and logo to `ProviderKind` in `Sources/Sipmeter/Model.swift`.
2. Add a function that returns its limits to `Sources/Sipmeter/Providers.swift`.
3. Add the logo to `Logos.swift` and the colour to `Theme.swift`.

## Credits

Sipmeter learned how to read these services from [CodexBar](https://github.com/steipete/CodexBar) by Peter Steinberger (MIT). If you want more services and more detail, use CodexBar. See [THIRD_PARTY.md](THIRD_PARTY.md).

## Licence

[MIT](LICENSE)
