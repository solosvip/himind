import Foundation
import Shared

// 图片那一套分类先建好的几个（图片页第 02 张）：有图片了才建，只建一回，用户删光了也不再冒出来。
extension CoreDatabase {
    /// 图片那一套先建好的几个，和各收什么（照画面归类时拿说明里的几样去认，PhotoMatch；用户能改）
    static let imageCategories = [
        (name: "界面", note: "软件、网页、手机应用的界面截图"),
        (name: "海报", note: "宣传海报：电影、展览、演出、旅行、活动"),
        (name: "插画", note: "画出来的画：插图、绘本、数字绘画"),
        (name: "照片", note: "相机拍的照片：人物、风景、建筑、食物、动物"),
        (name: "图表", note: "数据图表：柱状图、折线图、饼图、流程图、信息图"),
        (name: "字体", note: "字体样张：展示一款字体的字母、文字"),
    ]
    private static let imageCategoriesStarted = "image_categories_started"
    private static let imageCategoriesDescribed = "image_categories_described"

    /// 有图片了，图片那一套先建几个常用的。只建一回（设置里记着）：用户删光了也不再建。这回建了回 true
    func startImageCategories(at time: Date) throws -> Bool {
        guard try setting(Self.imageCategoriesStarted) == nil, try categories.anyImage() else { return false }
        let empty = try !categories.all().contains { $0.source == "image" }
        if empty {
            for one in Self.imageCategories { _ = try categories.setNote(try categories.create(one.name, in: "image", at: time).id, to: one.note) }
            try setSetting(Self.imageCategoriesDescribed, Self.timestamp(time))
        }
        try setSetting(Self.imageCategoriesStarted, Self.timestamp(time))
        return empty
    }

    /// v0.4.758 建的那几个没带说明：名字没改过、还没写说明的补上。只补一回，用户删掉说明以后不再补
    func describeImageCategories(at time: Date) throws {
        guard try setting(Self.imageCategoriesStarted) != nil, try setting(Self.imageCategoriesDescribed) == nil else { return }
        for one in try categories.all() where one.source == "image" && one.parent == nil && one.note == nil {
            if let note = Self.imageCategories.first(where: { $0.name == one.name })?.note { _ = try categories.setNote(one.id, to: note) }
        }
        try setSetting(Self.imageCategoriesDescribed, Self.timestamp(time))
    }
}

extension ItemCategories {
    /// 存过图片没有
    fileprivate func anyImage() throws -> Bool { try !database.rows("SELECT 1 FROM items WHERE source = 'image' LIMIT 1").isEmpty }
}
