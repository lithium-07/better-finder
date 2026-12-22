# Homebrew cask for signed prereleases (1.0.0-beta.N) for testers. Lives in the tap repository
# (github.com/lithium-07/homebrew-tap); scripts/update-cask.sh fills in version and sha256.
cask "betterfinder@beta" do
  version "0.0.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/lithium-07/better-finder/releases/download/v#{version}/BetterFinder-#{version}.dmg"
  name "BetterFinder Beta"
  desc "Beta: find recent files fast, with filters that hide code and system clutter"
  homepage "https://github.com/lithium-07/better-finder"

  conflicts_with cask: "betterfinder"
  depends_on macos: :sonoma

  app "BetterFinder.app"

  zap trash: [
    "~/Library/Application Support/BetterFinder/Cache",
    "~/Library/Preferences/com.betterfinder.app.plist",
  ]
end
