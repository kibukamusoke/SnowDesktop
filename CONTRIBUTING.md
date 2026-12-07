# Contributing to SnowDesktop

Contributions are welcome: bug fixes, new weather effects, performance work, docs. Thanks for helping.

## Getting set up

You need macOS 13+ and Xcode 15+ (or the Command Line Tools).

```bash
git clone https://github.com/kibukamusoke/SnowDesktop.git
cd SnowDesktop
./build.sh && open build/SnowDesktop.app
```

Or `open Package.swift` and press Run in Xcode. There are no dependencies beyond the macOS SDK.

To see an effect without waiting for the weather, use the **Effect** picker in the menu.

## Making a change

1. For anything bigger than a small fix, open an issue first so we can agree on the approach.
2. Fork, then branch from `main`.
3. Keep pull requests focused: one change per PR.
4. Make sure `./build.sh` succeeds. CI runs the same build on every PR.
5. Say what you changed and how you tested it. For visual changes, a screenshot or short screen recording helps a lot.

## Things to keep in mind

- **It runs all day.** SnowDesktop sits on the desktop permanently, so idle CPU and GPU use matter. Keep the pause behaviour working (sleep, lock, Low Power Mode, occlusion, idle scene).
- **No asset files.** Particle textures are drawn in code (`Textures.swift`).
- **No API keys.** Weather comes from Open-Meteo, which is free and keyless. Keep it that way.
- **Match the surrounding style.** Short comments that explain why, not what.

The README has a file-by-file map under "How it works" and the tuning constants under "Tuning".

## Releasing (maintainers)

1. Update `CFBundleShortVersionString` (and bump `CFBundleVersion`) in `Resources/Info.plist`.
2. Add the version to `CHANGELOG.md`.
3. Commit, then tag and push:

   ```bash
   git tag v1.2.3 && git push origin v1.2.3
   ```

The Release workflow builds the universal DMG and publishes it as a GitHub Release. The tag must match the Info.plist version. Creating the release (and tag) from the GitHub Releases page works too: the workflow attaches the DMG to it.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
