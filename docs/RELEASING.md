# Releasing

A release is made on a Mac, not by GitHub, so the certificate never leaves the keychain. It needs:

- A "Developer ID Application" certificate in the keychain.
- `.env.release` in this folder, readable only by you and ignored by git:

  | Name | What it is |
  |---|---|
  | `ASC_KEY_ID`, `ASC_ISSUER_ID` | An App Store Connect API key, with which Apple notarizes the app |
  | `ASC_KEY_P8` | The `.p8` file of that key, as base64 in one line |
  | `SPARKLE_PRIVATE_ED_KEY` | Signs updates. Its public half is in `scripts/release.sh`, and in every app that is out there. If it is lost, those apps never update again |

- `gh`, logged in to an account that can write to this repository and to `layernine-dev/homebrew-tap`.

## Steps

1. `python3 scripts/recipes.py` updates the list of recipes that "Recipes" offers. Look at what it changed, and commit it.
2. Push everything to `main`, and wait for the checks on GitHub.
3. Write what changed for users into a Markdown file outside the repository. The app shows it before it updates.
4. Stop the running apps: `pkill -x OxyglobinDev` and `pkill -x Oxyglobin`.
5. Try it: `DRY_RUN=1 scripts/release.sh X.Y.Z NOTES.md` does all but publish, and leaves the files in `dist/release`.
6. Publish it: `scripts/release.sh X.Y.Z NOTES.md`.

The script checks, builds, signs and notarizes, and then publishes:

| File | For |
|---|---|
| `Oxyglobin-X.Y.Z.dmg` | People who install it, and Homebrew |
| `Oxyglobin-X.Y.Z.zip`, `appcast.xml` | Apps that update themselves. They ask for `appcast.xml` of the latest release |
| `plugin-*.zip` | "Get Plugins". The app has their hashes, so these belong to exactly this version |

Last, it updates the cask in [`layernine-dev/homebrew-tap`](https://github.com/layernine-dev/homebrew-tap). If only that failed, put
`dist/release/oxyglobin.rb` there by hand.

Never replace a file of a published release. Make a new version instead.

## Afterwards

Replace the app in `/Applications` with the released one, not with the build in `dist/`:

1. Download it to a new temporary folder: `gh release download vX.Y.Z --pattern "Oxyglobin-X.Y.Z.zip" --dir <folder>`. Unpack it there with
   `ditto -x -k`.
2. Go on only if `codesign --verify --deep --strict` and `spctl --assess --type exec` accept it, and its version is the new one.
3. `pkill -x Oxyglobin`, remove `/Applications/Oxyglobin.app`, and `ditto` the new one there.
4. `open /Applications/Oxyglobin.app`, and check that this is the one that runs.
