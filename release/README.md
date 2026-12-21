# Making a release

1. Set the version in `project.yml` and run `xcodegen`. The build number is the commit count, so there is nothing to change.
2. Put the date on the version in `CHANGELOG.md`. That text is also shown on GitHub and in the update window.
3. Merge that to `main`.
4. Make the release on a Mac or on GitHub, as described below. Both end with a **draft** release.
5. Download the DMG from the draft, try it, and publish. Only then do the download link, Homebrew and automatic updates find
   it.

## On a Mac

```sh
NOTARY_PROFILE=<name> scripts/release.sh
gh release create v0.2.0 dist/SVGlance.dmg dist/appcast.xml dist/SHA256SUMS.txt --draft --title "SVGlance 0.2.0"
```

It needs a "Developer ID Application" certificate in the keychain, a login for Apple's check saved with
`xcrun notarytool store-credentials <name>`, and the update key (see below). `SIGN=0 scripts/release.sh` makes a build for
your own Mac without any of that.

The layout of the DMG window is set through Finder. Where that is not possible, as on GitHub without a screen, the DMG works
but has a plain window.

## On GitHub

Push a tag with the same version, for example `v0.2.0`. The release workflow does the rest. It needs six repository secrets,
listed at the top of [`.github/workflows/release.yml`](../.github/workflows/release.yml).

## The update key

Installed copies only accept updates signed with this key. It is in the maintainer's login keychain, under "Private key for
signing Sparkle updates" with the account `svglance`. The public half is in `project.yml`.

**Keep a copy somewhere safe.** Without it, installed copies can never update again. `generate_keys`, which comes with
Sparkle, saves it to a file: `generate_keys --account svglance -x <file>`.
