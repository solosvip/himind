import Foundation
import Shared

// 识别图片文字用哪一种（图片文字第 01 张）：Mac 自带的（没选过就是它）、本机下载的小模型、看得懂图的模型、不使用。
// 选模型的：新收藏的图片都要发过去，先要用户点过同意（发给谁按域名记，内容不出这台电脑的不用）；再拿一张写着几个数的小图试一回，看不了图的说清楚、不换。
extension AIModelBook {
    enum PictureChoice: Sendable {
        case off, mac, local
        case asked(any AIAsker)
    }

    private static let pictures = AIModelAPI.Feature.readPictures.rawValue
    /// 不找模型的那两种
    static let ownPictures = [AIModelAPI.macPictures, AIModelAPI.localPictures]

    /// 选的那个删了、不认得了：照没选过的用 Mac 自带的
    func pictureReader() async throws -> PictureChoice {
        switch try await library.storedAIModels().uses[Self.pictures] {
        case AIModelAPI.unused: return .off
        case nil, AIModelAPI.macPictures: return .mac
        case AIModelAPI.localPictures: return .local
        default: return try await asker(for: .readPictures).map(PictureChoice.asked) ?? .mac
        }
    }

    func usePictures(_ use: AIModelAPI.Use) async throws -> AIModelAPI.Models {
        let own = use.model.map(Self.ownPictures.contains) ?? true
        if own {
            guard use.effort == nil else { throw Rejection.badRequest("这种方式不能选择思考深度") }
            return try await present(try await library.updateAIModels { stored in
                stored.uses[Self.pictures] = use.model ?? AIModelAPI.unused
                (stored.toolModels[Self.pictures], stored.efforts[Self.pictures]) = (nil, nil)
            })
        }
        let id = use.model ?? "", toolModel = try Self.localModel(use.toolModel ?? ""), before = try await library.storedAIModels()
        let online = before.models.first { $0.id == id }
        guard let asker = try asker(id, .init(model: toolModel, effort: use.effort), in: before) else {
            throw online == nil ? Self.gone : Rejection.badRequest("识别图片文字需要能看图、能回答的模型")
        }
        if use.effort != nil, let why = Self.noEffort(online, id) { throw Rejection.badRequest(why) }
        guard use.agree || !before.needsAgreement(for: id, in: before.agreedPictures) else {
            throw Rejection(status: 409, message: "新收藏的图片会发给它识别，需要你先同意")
        }
        // 接口的模型有的看不了图：换过去以前先试一张。本机的 AI 工具、ChatGPT 都看得了，不试
        if online != nil {
            do { try await AskedPictures(asker: asker).sees() } catch {
                AgentLog.write("给「识别图片文字」选「\(asker.name)」没成：\(error.message)")
                throw Rejection(status: 400, message: error.message)
            }
        }
        return try await present(try await library.updateAIModels { stored in
            guard online == nil || stored.models.contains(where: { $0.id == id }) else { throw Self.gone }
            if use.agree, let recipient = stored.recipient(id), !stored.agreedPictures.contains(recipient) { stored.agreedPictures.append(recipient) }
            stored.uses[Self.pictures] = id
            stored.toolModels[Self.pictures] = online == nil ? toolModel : nil
            stored.efforts[Self.pictures] = use.effort?.rawValue
        })
    }
}
