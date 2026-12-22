# Homebrew cask for signed prereleases (1.0.0-beta.N) for testers. Lives in the tap repository
# (github.com/lithium-07/homebrew-tap); scripts/update-cask.sh fills in version and sha256.
cask "betterfinder@beta" do
  version "1.0.0-beta.1"
  sha256 "f07c9e92b083f62a69f764a39d7e39eb7d81c631efb5863d439dcabc03eb27ce"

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
