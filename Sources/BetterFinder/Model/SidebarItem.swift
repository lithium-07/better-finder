import Foundation
import BetterFinderCore

enum SidebarItem: Hashable {
    case recents(RecentsKind)
    case folder(URL)
}

enum SearchScope: Hashable {
    case current, everywhere
}
