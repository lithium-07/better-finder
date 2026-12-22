# Homebrew cask for signed releases (ROADMAP v0.7). Lives in a tap repository
# (github.com/lithium-07/homebrew-tap); scripts/update-cask.sh fills in version and sha256.
cask "betterfinder" do
  version "0.0.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/lithium-07/better-finder/releases/download/v#{version}/BetterFinder-#{version}.dmg"
  name "BetterFinder"
  desc "Find recent files fast, with filters that hide code and system clutter"
  homepage "https://github.com/lithium-07/better-finder"

  livecheck do
    url :url
    strategy :github_latest
  end

  conflicts_with cask: "betterfinder@beta"
  depends_on macos: :sonoma

  app "BetterFinder.app"

  zap trash: [
    "~/Library/Application Support/BetterFinder/Cache",
    "~/Library/Preferences/com.betterfinder.app.plist",
  ]
end
