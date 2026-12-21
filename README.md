<p align="center">
  <img src="docs/images/hero.png" alt="SVGlance: see every SVG in Finder. Three white SVG files are blank without SVGlance and easy to see with it." width="100%">
</p>

<p align="center">
  <a href="https://github.com/Alexanderhnj/svglance/releases/latest"><img src="https://img.shields.io/badge/download-macOS%2013%2B-a96500?logo=apple&logoColor=white" alt="Download for macOS 13 or later"></a>
  <a href="https://github.com/Alexanderhnj/svglance/actions/workflows/test.yml"><img src="https://github.com/Alexanderhnj/svglance/actions/workflows/test.yml/badge.svg" alt="Tests"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-34c759" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/Swift-6-f05138?logo=swift&logoColor=white" alt="Swift 6">
</p>

<p align="center">
  <b><a href="https://github.com/Alexanderhnj/svglance/releases/latest">Download</a></b> ·
  <a href="#install">Install</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

## What is SVGlance?

macOS shows SVG files on a white background, so white drawings can't be seen. SVGlance is a free menu bar app that
gives the SVG files in your folders icons you can see, and opens SVGs in a small, fast viewer.

| Finder without SVGlance | Finder with SVGlance |
|---|---|
| ![White SVG files look like blank squares in Finder.](docs/images/finder-plain.png) | ![The same files with SVGlance icons. White drawings are on dark tiles.](docs/images/finder-new.png) |

## What it does

- **Icons you can see.** Light drawings get a dark tile, dark drawings a light one. New and changed files in your
  folders, and the folders inside them, are kept up to date.
- **The drawing is never changed.** The icon is stored next to the file's contents, the same way Finder does it. You can take
  the icons away again, and icons you picked yourself are left alone.
- **A viewer that fits the drawing.** It picks a background your drawing stands out on. Zoom, move, turn, and flip
  through the folder with the arrow keys. When you save the file in your editor, the picture follows.
- **PNG in one step.** Copy the drawing with <kbd>⌘C</kbd> or save it with <kbd>⌘E</kbd>, in the size you want and with a
  transparent background.
- **Careful with strange files.** Scripts never run, and linked files and web addresses are never loaded.
- **Private.** No account, no analytics, and your files stay on your Mac.

<p align="center">
  <picture>
    <source srcset="docs/images/viewer-colour-dark.png" media="(prefers-color-scheme: dark)">
    <img src="docs/images/viewer-colour-light.png" alt="The viewer with a colourful landscape on a grey checkerboard and the other SVG files of the folder on the left." width="100%">
  </picture>
</p>

## Install

1. Download `SVGlance.dmg` from the [latest release](https://github.com/Alexanderhnj/svglance/releases/latest), open it
   and drag **SVGlance** to Applications.
2. Open SVGlance and choose a folder with SVG files. It lives in the menu bar.
3. To keep new files up to date after a restart, turn on **Open at login** in Settings.

SVGlance is in beta. If a release is not signed by Apple yet, macOS warns you the first time. You can then allow it in
System Settings, under Privacy & Security.

Needs macOS 13 Ventura or later, on a Mac with Apple silicon or Intel.

### Keyboard

| Keys | What |
|---|---|
| <kbd>←</kbd> <kbd>→</kbd> | Previous and next file |
| <kbd>⌘+</kbd> <kbd>⌘−</kbd> | Zoom. You can also pinch, or scroll with <kbd>⌘</kbd> |
| <kbd>⌘0</kbd> <kbd>⌘9</kbd> | Actual size, fit the window |
| <kbd>⌘R</kbd> | Rotate |
| <kbd>⌘C</kbd> <kbd>⌥⌘C</kbd> | Copy as PNG, copy the SVG code |
| <kbd>⌘E</kbd> | Export as PNG |
| <kbd>⌘F</kbd> | Filter the files |
| <kbd>⇧⌘R</kbd> | Show in Finder |

## Good to know

- **Quick Look.** SVGlance has its own Quick Look preview and thumbnails, but newer versions of macOS use Apple's for SVG
  files, and an app can't change that. The icons and the viewer work everywhere.
- **Drawing.** SVGlance uses the SVG renderer in macOS. It is fast and safe, but a few advanced effects can look
  different from a browser. Linked pictures show a red cross, because they are never loaded.
- **Large files.** The viewer opens files up to 50 MB. Icons are made for files up to 10 MB.
- **Folders.** Hidden folders, apps and `node_modules` are skipped, and so are iCloud files that are not on your Mac.
- **Space.** An icon takes about 100 KB per file.

## Privacy

Everything happens on your Mac. The only thing SVGlance asks the internet for is the newest version number, from
GitHub once a day, and you can turn that off in Settings. The details are in [PRIVACY.md](PRIVACY.md).

## Build from source

You need Xcode 26 or later.

```sh
git clone https://github.com/Alexanderhnj/svglance.git
cd svglance
xcodebuild -project "SVG Glance.xcodeproj" -scheme SVGlance -derivedDataPath build \
  SVGLANCE_BUNDLE_ID=com.example.svglance CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build
open build/Build/Products/Debug/SVGlance.app
```

The extra settings sign the app for your own Mac, and give it its own name so it does not share folders and
settings with an SVGlance you have installed.

Run the tests with:

```sh
xcodebuild -project "SVG Glance.xcodeproj" -scheme SVGlance -derivedDataPath build \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= test
```

The Xcode project is made from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). Change
`project.yml` and run `xcodegen`, not the project file.

| Folder | What |
|---|---|
| `SVG Glance/App` | Start, menus, updates |
| `SVG Glance/Folders` | Folder access, watching, and the Finder icons |
| `SVG Glance/Viewer` | The viewer window |
| `SVG Glance/Settings` | Settings and the welcome window |
| `SVGlanceShared` | Reading and drawing SVGs, used by the app and both extensions |
| `SVGlanceQuickLook`, `SVGlanceThumbnail` | The Quick Look extensions |
| `design` | Sources for the icons and pictures. `scripts/make-icons.sh` builds them |
| `docs` | The website |

How a release is made is in [release/README.md](release/README.md).

## Contributing

Reports of SVGs that look wrong, bugs and ideas are all welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
