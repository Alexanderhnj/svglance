# Security

SVG files can come from anywhere, and SVGlance opens them, so security problems matter. If you find one, please report it
privately with [a security advisory](https://github.com/Alexanderhnj/svglance/security/advisories/new), not in a public
issue. It will be looked at as soon as possible.

Things worth reporting:

- an SVG file that runs a script, loads a linked file or web address, or reads another file,
- an SVG file that crashes or freezes the app or the Quick Look extensions,
- a way to make SVGlance read or change files outside the folders you chose,
- a way to make SVGlance change the contents of an SVG file.

## How SVGlance protects you

- The app and both extensions run in the macOS sandbox. They only reach folders and files you choose.
- SVGs are drawn by the renderer in macOS, not by a browser. `SVGSafetyTests` checks that it does not run scripts, load
  linked files or expand outside entities.
- Files over 50 MB are not opened.

Only the latest release gets fixes.
