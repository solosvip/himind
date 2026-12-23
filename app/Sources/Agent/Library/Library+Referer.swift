import Foundation

extension Library {
    /// 下这个文件时要带的来路（Source.sendsReferer，网页这条线第 02 张）：和浏览器一样只写到网站，不带是哪一页。不用带、查不到是 nil
    func referer(of target: DownloadRecords.Job.Target) -> String? {
        // 头像（网站图标）不带：网站自己的图标谁来要都给
        guard case .file(let item, _) = target else { return nil }
        return referer(item: item)
    }

    /// 这一条里的东西去它自己的网站要时带的来路（原版补图、补字体也照它，PageParts）
    func referer(item: Int64) -> String? {
        guard let found = try? database.detailItem(item), source(found.source)?.sendsReferer == true,
              let page = URLComponents(string: found.url), let scheme = page.scheme, let host = page.encodedHost else { return nil }
        return scheme + "://" + host + (page.port.map { ":\($0)" } ?? "") + "/"
    }
}
