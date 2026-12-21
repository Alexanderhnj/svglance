# Contributing to SVGlance

Thanks for helping. SVGlance is a small project, so the simplest contributions help the most.

## Report an SVG that looks wrong

This is the most useful thing you can do. [Open an issue](https://github.com/Alexanderhnj/svglance/issues/new/choose) with
the "An SVG looks wrong" form and add the file, or a small one with the same problem. Only share files you are allowed to
share.

## Work on the code

1. Fork the repository and make a branch.
2. Build the app and run the tests as described in the [README](README.md#build-from-source).
3. Keep the change small. One fix or feature per pull request.
4. Open a pull request against `main` and fill in the template.

### What a pull request needs

- **The tests pass.** They run on every pull request.
- **A test for the change** if it touches reading SVGs, icons, folders or watching. The test should fail without your change.
- **You tried it.** `scripts/try-app.sh` runs a debug build on sample files. By hand, use a folder with copies and the build command from the README. It keeps your build apart from an
  SVGlance you have installed.
- **Pictures** in light and dark mode if it changes how something looks.

### What to keep in mind

- SVGlance stays small, native and private. No packages without talking about it in an issue first, and nothing that
  sends files anywhere.
- Files nobody opened on purpose are only drawn by the helper in its sandbox. Nothing changes the contents of an SVG.
- Drawing and folder work stays off the main thread, so the app never freezes on a large file.
- Everything works with the keyboard and has a name in VoiceOver.
- Words in the app are plain and short.
- Change `project.yml` and run `xcodegen`, not the project file. Icons and pictures come from `design/`; run
  `scripts/make-icons.sh` after changing them.

### Taking screenshots

Debug builds read these variables:

| Variable | What |
|---|---|
| `SVGLANCE_TEST_HOME` | A folder with sample files to use as the home folder, so your own files stay as they are |
| `SVGLANCE_TEST_OPEN` | What to open: `first`, `folders`, `about` or `popover` |
| `SVGLANCE_TEST_DARK` | `1` for dark mode, `0` for light |

## License

By contributing you agree that your contribution is released under the [MIT License](LICENSE).
