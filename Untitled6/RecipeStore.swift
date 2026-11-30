import SwiftUI

// MARK: - Recipe

/// A saved development recipe: a film stock developed with a developer, dilution,
/// a total development time and an agitation rhythm.
struct DevelopmentRecipe: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var filmStock: String = ""
    var developer: String = ""
    var dilution: String = ""
    var totalSeconds: Int = 7 * 60 + 30
    var rhythm: AgitationRhythm = .invert60

    /// "Rodinal · 1+50" — the developer as it is written on the bottle.
    var developerLine: String {
        [developer, dilution].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// "7:30"
    var timeText: String {
        DevelopClock.text(Double(totalSeconds))
    }
}

// MARK: - Store

@MainActor
final class RecipeStore: ObservableObject {
    @Published private(set) var recipes: [DevelopmentRecipe] = []

    private static let fileURL: URL = {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return directory.appendingPathComponent("rollmark-recipes.json")
    }()

    init() {
        load()
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: Self.fileURL),
              let decoded = try? JSONDecoder().decode([DevelopmentRecipe].self, from: data) else { return }
        recipes = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(recipes) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    // MARK: Recipes

    /// Every recipe kept for `stock`, in developer order. A stock left blank matches nothing.
    func stockRecipes(for stock: String) -> [DevelopmentRecipe] {
        let trimmed = stock.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        return recipes
            .filter { $0.filmStock.caseInsensitiveCompare(trimmed) == .orderedSame }
            .sorted { a, b in
                a.developer.localizedCaseInsensitiveCompare(b.developer) == .orderedAscending
            }
    }

    func add(_ recipe: DevelopmentRecipe) {
        recipes.append(recipe)
        save()
    }

    func update(_ recipe: DevelopmentRecipe) {
        guard let index = recipes.firstIndex(where: { $0.id == recipe.id }) else { return }
        recipes[index] = recipe
        save()
    }

    func delete(_ recipe: DevelopmentRecipe) {
        recipes.removeAll { $0.id == recipe.id }
        save()
    }
}
