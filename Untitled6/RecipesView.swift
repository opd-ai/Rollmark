import SwiftUI

// MARK: - Recipes screen

struct RecipesView: View {
    @ObservedObject var recipes: RecipeStore

    @State private var editor: RecipeEditorTarget?
    @State private var recipePendingDeletion: DevelopmentRecipe?

    private var all: [DevelopmentRecipe] { recipes.recipes }

    private var stockCount: Int {
        Set(all.map(\.filmStock)).count
    }

    private var developerCount: Int {
        Set(all.map(\.developer)).count
    }

    /// The recipes in reading order: grouped by film stock, then by developer.
    private var groups: [RecipeGroup] {
        Dictionary(grouping: all) { $0.filmStock }
            .map { stock, recipes in
                RecipeGroup(
                    stock: stock,
                    recipes: recipes.sorted { a, b in
                        a.developer.localizedCaseInsensitiveCompare(b.developer) == .orderedAscending
                    }
                )
            }
            .sorted { $0.stock.localizedCaseInsensitiveCompare($1.stock) == .orderedAscending }
    }

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()

            if all.isEmpty {
                EmptyRecipesView {
                    editor = .new
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        RecipesSummaryCard(
                            recipeCount: all.count,
                            stockCount: stockCount,
                            developerCount: developerCount
                        )

                        ForEach(groups) { group in
                            VStack(alignment: .leading, spacing: 10) {
                                stockHeader(for: group)

                                ForEach(group.recipes) { recipe in
                                    RecipeCard(recipe: recipe) {
                                        editor = .existing(recipe)
                                    }
                                    .contextMenu {
                                        Button {
                                            editor = .existing(recipe)
                                        } label: {
                                            Label("Edit recipe", systemImage: "pencil")
                                        }
                                        Button(role: .destructive) {
                                            recipePendingDeletion = recipe
                                        } label: {
                                            Label("Delete recipe", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .animation(.snappy(duration: 0.3), value: all)
                }
            }
        }
        .navigationTitle("Recipes")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editor = .new
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
                .accessibilityLabel("Add recipe")
            }
        }
        .sheet(item: $editor) { target in
            RecipeFormView(recipes: recipes, recipe: target.recipe)
        }
        .confirmationDialog(
            "Delete this recipe?",
            isPresented: Binding(
                get: { recipePendingDeletion != nil },
                set: { if !$0 { recipePendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete recipe", role: .destructive) {
                if let recipe = recipePendingDeletion {
                    recipes.delete(recipe)
                }
                recipePendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                recipePendingDeletion = nil
            }
        } message: {
            Text("The develop timer keeps the time it last used for this film stock.")
        }
        .tint(Palette.amber)
        .preferredColorScheme(.dark)
    }

    private func stockHeader(for group: RecipeGroup) -> some View {
        HStack(spacing: 8) {
            Text(group.stock)
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .kerning(1)
                .foregroundStyle(Palette.paperMuted)
                .lineLimit(1)

            Text("\(group.recipes.count)")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.amber)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Palette.amber.opacity(0.18)))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(group.stock), \(group.recipes.count) \(group.recipes.count == 1 ? "recipe" : "recipes")")
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Sheet

/// The Recipes screen ready to be presented over the develop timer or the roll log.
struct RecipesSheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var recipes: RecipeStore

    var body: some View {
        NavigationStack {
            RecipesView(recipes: recipes)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Close") { dismiss() }
                    }
                }
        }
        .tint(Palette.amber)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Grouping

private struct RecipeGroup: Identifiable {
    let stock: String
    let recipes: [DevelopmentRecipe]

    var id: String { stock }
}

// MARK: - Summary card

private struct RecipesSummaryCard: View {
    let recipeCount: Int
    let stockCount: Int
    let developerCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                summaryStat(value: recipeCount, label: recipeCount == 1 ? "Recipe" : "Recipes")
                separator
                summaryStat(value: stockCount, label: stockCount == 1 ? "Stock" : "Stocks")
                separator
                summaryStat(value: developerCount, label: developerCount == 1 ? "Developer" : "Developers")
                Spacer(minLength: 0)
            }

            Rectangle()
                .fill(Palette.ink.opacity(0.12))
                .frame(height: 1)

            Text("Tap a recipe in the develop timer to fill in its time and agitation.")
                .font(.caption)
                .foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(RecipePaperCard())
    }

    private var separator: some View {
        Rectangle()
            .fill(Palette.ink.opacity(0.12))
            .frame(width: 1, height: 30)
            .padding(.horizontal, 12)
    }

    private func summaryStat(value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Palette.inkSecondary)
                .kerning(1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

// MARK: - Recipe card

private struct RecipeCard: View {
    let recipe: DevelopmentRecipe
    let onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Palette.ink)
                        Image(systemName: "flask")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Palette.amber)
                    }
                    .frame(width: 42, height: 42)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(recipe.developer)
                            .font(.system(.title3, design: .serif).weight(.semibold))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Text(recipe.dilution.isEmpty ? "No dilution noted" : "Dilution \(recipe.dilution)")
                            .font(.caption)
                            .foregroundStyle(recipe.dilution.isEmpty ? Palette.inkSecondary.opacity(0.65) : Palette.inkSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "pencil")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Palette.amber)
                        .padding(8)
                        .background(Circle().fill(Palette.amber.opacity(0.14)))
                }

                Rectangle()
                    .fill(Palette.ink.opacity(0.12))
                    .frame(height: 1)

                HStack(alignment: .top, spacing: 14) {
                    spec(title: "Time", value: recipe.timeText)

                    Rectangle()
                        .fill(Palette.ink.opacity(0.12))
                        .frame(width: 1, height: 26)

                    spec(title: "Agitation", value: recipe.rhythm.shortTitle)

                    Spacer(minLength: 0)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(RecipePaperCard())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit \(recipe.developer) for \(recipe.filmStock)")
        .accessibilityValue("\(recipe.timeText), \(recipe.rhythm.title)")
        .accessibilityHint("Opens the recipe editor")
    }

    private func spec(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .kerning(1)
                .foregroundStyle(Palette.inkSecondary)

            Text(value)
                .font(.system(.footnote, design: .monospaced).weight(.semibold))
                .foregroundStyle(Palette.amber)
                .lineLimit(1)
        }
    }
}

// MARK: - Empty state

private struct EmptyRecipesView: View {
    let onAdd: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "flask")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Palette.amber)

            Text("Your recipes, kept together")
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.paper)
                .multilineTextAlignment(.center)

            Text("Save a film stock with its developer, dilution, total time and agitation, then tap it in the develop timer to set the tank.")
                .font(.subheadline)
                .foregroundStyle(Palette.paperMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 290)

            Button(action: onAdd) {
                Text("Add your first recipe")
                    .font(.headline)
                    .foregroundStyle(Palette.paper)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Palette.amber))
            }
            .buttonStyle(.plain)
        }
        .padding(24)
    }
}

// MARK: - Recipe editor

private enum RecipeEditorTarget: Identifiable {
    case new
    case existing(DevelopmentRecipe)

    var id: String {
        switch self {
        case .new: return "new"
        case .existing(let recipe): return recipe.id.uuidString
        }
    }

    var recipe: DevelopmentRecipe? {
        switch self {
        case .new: return nil
        case .existing(let recipe): return recipe
        }
    }
}

private struct RecipeFormView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var recipes: RecipeStore
    let existingRecipe: DevelopmentRecipe?

    @State private var filmStock: String
    @State private var developer: String
    @State private var dilution: String
    @State private var timeField: String
    @State private var rhythm: AgitationRhythm
    @State private var showingDelete = false

    init(recipes: RecipeStore, recipe: DevelopmentRecipe? = nil) {
        self.recipes = recipes
        self.existingRecipe = recipe
        _filmStock = State(initialValue: recipe?.filmStock ?? "")
        _developer = State(initialValue: recipe?.developer ?? "")
        _dilution = State(initialValue: recipe?.dilution ?? "")
        _timeField = State(initialValue: recipe.map { DevelopClock.text(Double($0.totalSeconds)) } ?? "7:30")
        _rhythm = State(initialValue: recipe?.rhythm ?? .invert60)
    }

    private var seconds: Int? { DevelopClock.seconds(from: timeField) }

    private var canSave: Bool {
        !filmStock.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !developer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && seconds != nil
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        FormCard(title: "Film & developer") {
                            LabeledField("Film stock *") {
                                TextField("e.g. Portra 400", text: $filmStock)
                                    .font(.body)
                                    .foregroundStyle(Palette.ink)
                            }

                            LabeledField("Developer *") {
                                TextField("e.g. Rodinal", text: $developer)
                                    .font(.body)
                                    .foregroundStyle(Palette.ink)
                            }

                            LabeledField("Dilution") {
                                TextField("e.g. 1+50", text: $dilution)
                                    .font(.body)
                                    .foregroundStyle(Palette.ink)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                            }
                        }

                        FormCard(title: "Total time") {
                            timeFieldRow
                            timeHint
                        }

                        FormCard(title: "Agitation") {
                            VStack(spacing: 8) {
                                ForEach(AgitationRhythm.allCases) { option in
                                    rhythmRow(option)
                                }
                            }
                        }

                        Button(action: save) {
                            Text(existingRecipe == nil ? "Save recipe" : "Save changes")
                                .font(.headline)
                                .foregroundStyle(Palette.paper)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(canSave ? Palette.amber : Palette.ink.opacity(0.3))
                                )
                        }
                        .disabled(!canSave)

                        if existingRecipe != nil {
                            deleteButton
                        }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(existingRecipe == nil ? "New recipe" : "Edit recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(Palette.amber)
        .confirmationDialog("Delete this recipe?", isPresented: $showingDelete, titleVisibility: .visible) {
            Button("Delete recipe", role: .destructive) {
                if let existingRecipe {
                    recipes.delete(existingRecipe)
                }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The develop timer keeps the time it last used for this film stock.")
        }
    }

    // MARK: Fields

    private var timeFieldRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            TextField("7:30", text: $timeField)
                .font(.system(.title2, design: .monospaced).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .tint(Palette.amber)
                .keyboardType(.numbersAndPunctuation)

            Text("min:sec")
                .font(.caption.weight(.medium))
                .foregroundStyle(Palette.inkSecondary)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.paperMuted))
    }

    private var timeHint: some View {
        Group {
            if seconds == nil {
                Text("Read as minutes:seconds — for example 7:30.")
                    .foregroundStyle(Color(red: 0.78, green: 0.30, blue: 0.24))
            } else {
                Text("How long the tank is filled for, start to stop.")
                    .foregroundStyle(Palette.inkSecondary)
            }
        }
        .font(.caption)
    }

    private func rhythmRow(_ option: AgitationRhythm) -> some View {
        let isOn = rhythm == option

        return Button {
            withAnimation(.snappy(duration: 0.2)) { rhythm = option }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(isOn ? Palette.amber : Palette.inkSecondary.opacity(0.5))

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isOn ? Palette.ink : Palette.inkSecondary)

                    Text(option.hint)
                        .font(.caption2)
                        .foregroundStyle(Palette.inkSecondary.opacity(0.9))
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isOn ? Palette.amber.opacity(0.12) : Palette.ink.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isOn ? Palette.amber.opacity(0.45) : .clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var deleteButton: some View {
        Button {
            showingDelete = true
        } label: {
            Text("Delete recipe")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(red: 0.78, green: 0.30, blue: 0.24))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color(red: 0.78, green: 0.30, blue: 0.24).opacity(0.5), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: Saving

    private func save() {
        let trimmedStock = filmStock.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDeveloper = developer.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDilution = dilution.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedStock.isEmpty, !trimmedDeveloper.isEmpty, let seconds else { return }

        if var recipe = existingRecipe {
            recipe.filmStock = trimmedStock
            recipe.developer = trimmedDeveloper
            recipe.dilution = trimmedDilution
            recipe.totalSeconds = seconds
            recipe.rhythm = rhythm
            recipes.update(recipe)
        } else {
            recipes.add(
                DevelopmentRecipe(
                    filmStock: trimmedStock,
                    developer: trimmedDeveloper,
                    dilution: trimmedDilution,
                    totalSeconds: seconds,
                    rhythm: rhythm
                )
            )
        }

        dismiss()
    }
}

// MARK: - Shared pieces

private struct RecipePaperCard: ViewModifier {
    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Palette.paper)
                .shadow(color: Palette.shadow.opacity(0.5), radius: 6, y: 3)
        )
    }
}
