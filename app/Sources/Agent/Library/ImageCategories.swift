import Foundation
import Shared

// 图片那一套分类先建好的几个（图片页第 02 张）：有图片了才建，只建一回，用户删光了也不再冒出来。
extension CoreDatabase {
    /// 图片那一套先建好的几个
    static let imageCategories = ["界面", "海报", "插画", "照片", "图表", "字体"]
    private static let imageCategoriesStarted = "image_categories_started"

    /// 有图片了，图片那一套先建几个常用的。只建一回（设置里记着）：用户删光了也不再建。这回建了回 true
    func startImageCategories(at time: Date) throws -> Bool {
        guard try setting(Self.imageCategoriesStarted) == nil, try categories.anyImage() else { return false }
        let empty = try !categories.all().contains { $0.source == "image" }
        if empty { for name in Self.imageCategories { _ = try categories.create(name, in: "image", at: time) } }
        try setSetting(Self.imageCategoriesStarted, Self.timestamp(time))
        return empty
    }
}

extension ItemCategories {
    /// 存过图片没有
    fileprivate func anyImage() throws -> Bool { try !database.rows("SELECT 1 FROM items WHERE source = 'image' LIMIT 1").isEmpty }
}
