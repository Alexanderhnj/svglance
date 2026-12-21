# Making a release

## The usual way

1. Set the version and build number in `project.yml` and run `xcodegen`.
2. Put the date on the version in `CHANGELOG.md`, and update `softwareVersion` in `docs/index.html`.
3. Merge that to `main`, then push a tag with the same version:

   ```sh
   git tag v0.2.0
   git push origin v0.2.0
   ```

4. The release workflow builds, signs and notarizes the app and makes a draft release. Download the DMG from the draft and
   try it, then publish the draft. The website's download button and the update check find it from then on.

The workflow needs five repository secrets for signing. They are listed at the top of
[`.github/workflows/release.yml`](../.github/workflows/release.yml).

## By hand

```sh
export SVGLANCE_SIGNING_IDENTITY="Developer ID Application"   # leave out for a build that only runs on this Mac
./scripts/build-release.sh
./scripts/package-dmg.sh
NOTARYTOOL_PROFILE="SVGlance Notary" ./scripts/notarize.sh    # run it without anything to see the other ways to sign in
./scripts/verify-release.sh
```

Everything ends up in `/private/tmp/svglance-release`. That keeps it away from iCloud, which adds data that breaks
signing. Set `SVGLANCE_RELEASE_DIR` to use another folder.

The layout of the DMG window is set through Finder. Where that is not possible, as in the release workflow without a
screen, the DMG works but has a plain window. `SVGLANCE_SKIP_DMG_STYLING=1` skips it.
