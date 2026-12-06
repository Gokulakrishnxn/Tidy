# Contributing to Tidy

Thanks for helping out! Bug reports, ideas and pull requests are all welcome.

## Reporting a bug

Open an [issue](https://github.com/Gokulakrishnxn/cleanmymac/issues) and include:

- your macOS version and Mac (Apple Silicon or Intel)
- what you did, what you expected, and what happened
- whether Tidy has Full Disk Access

## Making a change

1. Fork the repo and create a branch: `git checkout -b my-change`
2. Install XcodeGen if you don't have it: `brew install xcodegen`
3. Generate and open the project: `xcodegen generate && open Tidy.xcodeproj`
4. Make your change and run the app (⌘R) to check it
5. Open a pull request describing what changed and why

## Guidelines

- **Safety first.** Anything that removes files must show results before removing them, and
  should move items to the Trash unless the user chose permanent deletion. New cleanup rules
  must never touch system-protected locations.
- **Project settings live in `project.yml`.** Don't edit build settings in Xcode; edit
  `project.yml` and run `xcodegen generate`.
- **Keep it native.** SwiftUI and system frameworks only; avoid adding dependencies.
- Match the existing style: small views, scanners that run off the main thread, and the shared
  `Layout.gutter` spacing.

By contributing, you agree your contributions are licensed under the [MIT License](LICENSE).
