import BetterFinderCore
import SwiftUI

struct FilterBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Chip(title: "All", symbol: nil, selected: model.filters.categories.isEmpty) {
                        model.filters.categories = []
                    }
                    ForEach(FileCategory.chips) { category in
                        Chip(title: category.title, symbol: category.symbol,
                             selected: model.filters.categories.contains(category)) {
                            model.toggleCategory(category)
                        }
                    }
                }
                .padding(.horizontal, 10)
            }

            if model.currentRecents != nil && !model.usesSpotlightSearch {
                Picker("Time range", selection: $model.filters.timeRange) {
                    ForEach(TimeRange.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                // An explicit width: `.fixedSize()` sometimes measured the menu before its title was
                // set and squeezed it to "L". 130 pt fits "Last 90 days" at the default text size.
                .frame(width: 130)
                .layoutPriority(1)
            }

            Menu {
                Section("Hide noise") {
                    Toggle("Code files", isOn: $model.filters.hideCode)
                    Toggle("Hidden & internal files", isOn: $model.filters.hideInternal)
                    Toggle("Developer folders (node_modules, build, .git…)", isOn: $model.filters.hideDeveloperFolders)
                    Toggle("Everything inside code repositories", isOn: $model.filters.hideInsideRepositories)
                    Toggle("~/Library (keeps iCloud Drive)", isOn: $model.filters.hideLibrary)
                    Divider()
                    Toggle("Collapse busy folders in Recents", isOn: $model.filters.collapseBursts)
                }
                Section("Search") {
                    Toggle("Match file contents, not just names", isOn: $model.filters.searchContents)
                }
                Divider()
                if !model.filters.excludedPaths.isEmpty {
                    Text("\(model.filters.excludedPaths.count) folder(s) excluded — manage in Settings")
                }
                Button("Reset Filters") {
                    let excluded = model.filters.excludedPaths
                    model.filters = FilterSettings()
                    model.filters.excludedPaths = excluded
                }
            } label: {
                Label("Filters", systemImage: activeNoiseFilters > 0
                      ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
            .fixedSize()
            .layoutPriority(1)
            .help("Choose which kinds of noise to hide")
        }
        .padding(.vertical, 6)
        .padding(.trailing, 10)
    }

    private var activeNoiseFilters: Int {
        let f = model.filters
        return [f.hideCode, f.hideInternal, f.hideDeveloperFolders, f.hideInsideRepositories, f.hideLibrary]
            .filter { $0 }.count + f.excludedPaths.count
    }
}

private struct Chip: View {
    let title: String
    let symbol: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).imageScale(.small) }
                Text(title)
            }
            .font(.callout)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(selected ? Color.accentColor : Color.secondary.opacity(0.12))
            )
            .foregroundStyle(selected ? Color.white : Color.primary)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
