# Security

SVG files can come from anywhere, and SVGlance opens them, so security problems matter. If you find one, please report it
privately with [a security advisory](https://github.com/Alexanderhnj/svglance/security/advisories/new), not in a public
issue. It will be looked at as soon as possible.

Things worth reporting:

- an SVG file that runs a script, loads a linked file or web address, or reads another file,
- an SVG file that crashes or freezes the app or the Quick Look extensions,
- a way to make SVGlance change files that are not SVGs, or folders you left out,
- a way out of the helper's sandbox,
- a way to make SVGlance install an update that did not come from this project,
- a way to make SVGlance change the contents of an SVG file.

## How SVGlance protects you

- Every SVG that gets an icon is opened by a small helper in the macOS sandbox. It has no access to files or the internet. If
  a file makes it crash or hang, the app carries on with the next one.
- The app itself is not in a sandbox, because it could not look after your whole home folder from inside one. The viewer and
  the preview for the Space key draw files there, when you open them yourself.
- Releases are signed and checked by Apple. Updates also need the project's own signature.
- SVGs are drawn by the renderer in macOS, not by a browser. `SVGSafetyTests` checks that it does not run scripts, load
  linked files or expand outside entities.
- Files over 50 MB are not opened.

Only the latest release gets fixes.
