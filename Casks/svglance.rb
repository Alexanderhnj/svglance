cask "svglance" do
  # Always the newest release. SVGlance keeps itself up to date after that.
  version :latest
  sha256 :no_check

  url "https://github.com/Alexanderhnj/svglance/releases/latest/download/SVGlance.dmg"
  name "SVGlance"
  desc "See every SVG in Finder"
  homepage "https://github.com/Alexanderhnj/svglance"

  auto_updates true
  depends_on macos: ">= :ventura"

  app "SVGlance.app"

  uninstall quit: "com.svglance.app"

  zap trash: [
    "~/Library/Caches/com.svglance.app",
    "~/Library/HTTPStorages/com.svglance.app",
    "~/Library/Preferences/com.svglance.app.plist",
  ]
end
