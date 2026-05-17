import Foundation
import SwiftData

@Model
public final class CachedScenario {
    @Attribute(.unique) public var id: String
    public var slug: String
    public var title: String
    public var stageRaw: String
    public var difficultyRaw: String
    public var detail: String
    public var sortOrder: Int
    public init(id: String, slug: String, title: String, stageRaw: String,
                difficultyRaw: String, detail: String, sortOrder: Int) {
        self.id = id
        self.slug = slug
        self.title = title
        self.stageRaw = stageRaw
        self.difficultyRaw = difficultyRaw
        self.detail = detail
        self.sortOrder = sortOrder
    }
}
