import Foundation
import SwiftData

@MainActor
public final class CacheStore {
    private let context: ModelContext
    public init(context: ModelContext) { self.context = context }

    public func replaceScenarios(_ scenarios: [Scenario]) {
        try? context.delete(model: CachedScenario.self)
        for s in scenarios {
            context.insert(CachedScenario(
                id: s.id, slug: s.slug, title: s.title, stageRaw: s.stage.rawValue,
                difficultyRaw: s.difficulty.rawValue, detail: s.description, sortOrder: s.sortOrder))
        }
        try? context.save()
    }

    public func scenarios() -> [Scenario] {
        let rows = (try? context.fetch(FetchDescriptor<CachedScenario>(
            sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        return rows.compactMap { r in
            guard let st = Stage(rawValue: r.stageRaw),
                  let df = Difficulty(rawValue: r.difficultyRaw) else { return nil }
            return Scenario(id: r.id, slug: r.slug, title: r.title, stage: st,
                            difficulty: df, description: r.detail, sortOrder: r.sortOrder)
        }
    }
}
