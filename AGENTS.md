# Instructions for coding agents

Sipmeter is a SwiftUI menu bar app for macOS 15 or newer. It is a plain Swift package without dependencies.

## Install it for the user

1. Check the system: `sw_vers -productVersion` must be 15 or higher, and `swift --version` must work. If Swift is missing, ask the user to run `xcode-select --install` and to confirm Apple's window.
2. Run `./install.sh`. It builds the app, copies it to `~/Applications`, starts it and adds a login item. It needs no `sudo`. Use `--no-login` if the user does not want it at login.
3. Verify: `pgrep -x Sipmeter` prints a process id, and `~/Applications/Sipmeter.app/Contents/MacOS/Sipmeter --check` prints one line per service.
4. Tell the user to look for the gauge icon in the menu bar. macOS may show a Keychain window; only the user can answer it (**Always Allow**).

What the lines of `--check` mean:

- `not set up on this Mac`: the service is not in use. Its card stays hidden. This is fine.
- `PROBLEM`: read the hint. If it asks for a sign-in, the user has to do that once.
- Kie.ai needs `KIE_API_KEY=...` in `~/.config/sipmeter/keys.env`. Ask the user to put the key there themselves, then run `chmod 600` on the file. Never print a key.

## Work on the code

- Build only: `./install.sh --build-only`
- Pictures with sample numbers: `.build/Sipmeter.app/Contents/MacOS/Sipmeter --snapshot docs/sipmeter-dark.png` (also writes `sipmeter-light.png`)
- `Providers.swift` fetches, `Model.swift` holds the data, `PopoverView.swift` draws, `Theme.swift` holds every colour and size.
- Never log or print tokens.
