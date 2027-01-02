import CryptoKit
import Foundation
import Shared
import Testing
@testable import Agent

// 核心库的结构只加不删（规格「资料库」，AGENTS.md G 段「数据迁移只增不删」）。
@Suite struct CoreDatabaseTests {
    /// 已经发出去的每一步的指纹。用户的库已经走过这些步骤，改了它们，用户的库和新装的就不一样了。
    /// 要改结构：在 CoreDatabase.migrations 末尾加一步（加在最后一段 CoreDatabase+Migrations90.swift 的末尾），再把那一步的指纹加在这里末尾（检查没过时会打出来）。
    static let shipped = [
        "0f4c5d3280c4d1191e2fe10769a11050fbfe6575bfc972a6aae7e021ada2f420",  // 第 1 步：收藏和它的成员（v0.4.31）
        "7dabdf5b804bbf4e6adbef5d3729acc04143abf38004733ea2d72fdba3fdab9e",  // 第 2 步：图片和头像的下载记录、设置（v0.4.33）
        "004e391d468b53d461b2130ec0522d137bdb3b10d8ab5a47c94cf93427eb6890",  // 第 3 步：列表里显示的正文、按保存时间排的索引（v0.4.34）
        "75297bfc2b06236e4434a049717c6bb05b091b157e691a91ab14cb93a8f4bc93",  // 第 4 步：只有链接时的待补全状态
        "32044911ff1ce30444b971ce2fea54ee5dd22f34ba03674c931e06d1188dd68c",  // 第 5 步：列表派生信息、缩略图和头像版本
        "a9dce9c081523982cfac50dd05b3aedce926de27b99b2870dfde7ea1fda6bbd2",  // 第 6 步：来源＋保存时间的列表索引
        "35b3276b2f84eb8e4538de284c791782193b87d0a550a4ecf5327c720667c776",  // 第 7 步：标星，只收未读、标星的索引（v0.4.79）
        "ce3ef37d524ac93cb74469b7dd4c4630507b96145552b02f6094be03d7c9f1a4",  // 第 8 步：分类，哪条在哪些分类里（v0.4.80）
        "8e3bf61b2acea71e1fbfa64bdfb45eb32e440f9a61b3105105ce29eb4a3da263",  // 第 9 步：作者（置顶），作者页按发布时间的索引（v0.4.81）
        "f887acf60d2165b5bb07a19329d9a79e5cc6d1a3d5f6c66fa540e9d77159679f",  // 第 10 步：删除名单（删掉的评论）（v0.4.82）
        "275c80d55d9b7a91fd5cba0980f7b9b2bde901143d907190c25d39d38f21a8ec",  // 第 11 步：废纸篓（放进去的时间），废纸篓的索引，列表的索引换成只收不在废纸篓里的（v0.4.83）
        "e7d6791b8817bac31ecf6de17e6266b6cde5529caaa7b7c092eee0894f798e2a",  // 第 12 步：关键词搜索要搜的字和两份全文索引（v0.4.87）
        "61f47bbf6dbf028bdc1c14419e7b3e4f7535587412dabf0eca785f662a8d5d94",  // 第 13 步：列表那一行的译文（v0.4.98）
        "92580fb1a98f3eddebadc121f5f873d21c2145a54e5b870f2db4b6f8fa6a73de",  // 第 14 步：备份目的地（v0.4.102）
        "2819d2e13d9b01c254c6d1c148d6cbbf500c68d115fd08bfef95109bc2003fd7",  // 第 15 步：服务器、对象存储的目的地在哪（v0.4.105）
        "ddfd85330f1e0df048edb73cc5961bebeb7cba960dfac14c631a5e5cb675786f",  // 第 16 步：自动备份要的上次试、上次清旧版本、上次通知的时间（v0.4.106）
        "046fa36684d1294affdb95aef150df7afa645535ec19a40eecf05e4fbca7dc04",  // 第 17 步：恢复演练的结果、上回通知没通过的时间（v0.4.110）
        "2a5d325217c16de7b9e3ffe6351e902971ba6758ca2f1288706c37ef026b9392",  // 第 18 步：不下载时列表显示的原网站小图地址（媒体下载第 01 张，v0.4.118）
        "9d2ed17373404e6df2c83ff0f1e7715f58c496409a50e791aa4284533957e41a",  // 第 19 步：视频存着的那档、刚挑还没下好的那档和没下成的原因、估的大小（媒体下载第 03 张，v0.4.122）
        "793d107330e76fdea4ab1e596bb2190a9fe63f94d7c14a1236da860e90c4bbbc",  // 第 20 步：转文字的队伍（排着、在转、没转成的视频）（视频转文字第 01 张，v0.4.124）
        "0c06db8a30085479824b4963f3a9546b41ed49cd7c6982af2e009b88162daf18",  // 第 21 步：转文字的队伍记在做哪一步（转文字、整理）（视频转文字第 05 张，v0.4.127）
        "15a86ed00fe640a538a34cd4ce4617e2abeb209996aa5dc8dfd243f5c7b938e5",  // 第 22 步：每个来源每 15 分钟存了几条的小表和跟着改它的触发器（第 1 段第 42 张，v0.4.132）
        "bea7b5040f4ffb7e631323475f2c0077f84f98b28d9695d9ea59acb0063c1a17",  // 第 23 步：转文字的队伍记下在转的视频因为内存不够排着等谁（本地模型统一管理第 03 张，v0.4.158）
        "05059d72677f11d3b8d68b114d10a23e6e794c2defa9240c75a230d9edb9f10d",  // 第 24 步：转文字的队伍记下在转的视频在等本机模型补装库（本地模型统一管理第 02 张，v0.4.159）
        "be20bf4b1fe03bc4f7b0ffd6b82d9e3b5135080f563e762b87cd290cbf343f3d",  // 第 25 步：备份位置里没有资料库编号的几份等着认领（备份整理第 01 张，v0.4.257）
        "733acf219ce162a0c926729e303286333dcff0adcd16c27626e28f87b7fc34bf",  // 第 26 步：单独下载的记号、视频封面的记号（下载与导出第 02 张，v0.4.259）
        "f10fef9b46751cc2c556715ce02a59c97d245e327473f9ac794bc7345a256252",  // 第 27 步：备份和本机哪里不一样、在哪一份里、有哪几份留存版本（备份整理第 03 张，v0.4.261）
        "b8eca1ca658ba5fb35f9bbd05d9a5f04c9acd6dc2b8af53bd25e48948b331172",  // 第 28 步：备份和本机不一样的每一处用户怎么定的、没做成的原因（备份整理第 05 张，v0.4.266）
        "b43821afe9d14c537c8d2d289a2832b33612b0b1b6587089e5c5676675a8a69c",  // 第 29 步：选了从备份删除的什么时候删、删到哪一步、上回删除的结果（备份整理第 06 张，v0.4.268）
        "9f476e932b32759c3504818ba3d73348f8519be617d64be10ce020509c93bef6",  // 第 30 步：文章的摘要（公众号这条线第 02 张，v0.4.317）
        "57cc2b30e1f8405836392c558893987c98d8124af7905877e40a31071a7e00b0",  // 第 31 步：还没存的公众号文章（公众号这条线第 09 张，v0.4.344）
        "eeb436b3cd02f567e8bfffb4a9642bb7cee7679eb9f1a76819f8f0ec4fc0291e",  // 第 32 步：分类自己挑的图标（待定第 32 张，v0.4.392）
        "630015556e15fca703e5c7d59298e2e37723d4c21126e0057264baff00b91079",  // 第 33 步：本机异常哪天发过系统通知（备份整理第 08 张，v0.4.407）
        "269cda553097bbbebf068c7a45a364568c7a093a2945fd6d483228ffb9d2d92c",  // 第 34 步：分类在哪个分类下面（v0.4.469）
        "3f319042f3770eb4c6330de0c2b241d8831538f75ee9575814e287079a8336f1",  // 第 35 步：移出收件箱的公众号文章、还不支持的网站的链接（v0.4.475）
        "14f54c835a477737b09bffd3047c14d710c243b2b4f6b6c350a068e07b728a15",  // 第 36 步：AI 自动放分类：谁放的、不再放的、排着队的、问过的（v0.4.476）
        "3ae715e8e1adcaba53246877d9e7e0a66889b5da834f872e49868f2d3d06fce3",  // 第 37 步：分类说明（v0.4.480）
        "6259898a1066c886b456b504ef8fb13a6c5058cef0c7e5846bd1486b4c071e28",  // 第 38 步：为什么收（原因表、哪一条记着哪几个、用户动过的）
        "85713c8637d55c7124ea41d4bb1be129954f9fa1c6d0e1c399bcdcfefc85f707",  // 第 39 步：新建分类以后在尚未归类里找一遍
        "cc554ec62400325495856e63527cf218014ac64accdbb2c06e4c1607eabc71b0",  // 第 40 步：收件箱的名单记哪个来源，半截推文搬进收件箱
        "d77cba85372f01f3a36f78901ad0c45cbb8337e2b5e3b8b5dcdade86ff451beb",  // 第 41 步：重建分类表，不同的上一层下面可以同名
        "8573a6e33b3fdec9a923a95b5c1a5be2c39f6642de6ce68f6985ddf458c52615",  // 第 42 步：备份位置记看到哪一刻为止、另一台 Mac 在写、要改标（v0.4.504）
        "ef27cd3b73715888b1b58c94472c20254ad30a0133508ed85c12811e502aa64b",  // 第 43 步：列表预览记图文有几张图（v0.4.516）
        "f22910e54a6c64baea7ec7674bffaa3a0650c4749518740381cdf1870a5d94fc",  // 第 44 步：列表预览记小红书视频笔记多长（v0.4.558）
        "38d4319ca8a3a1fefe4bd9d59f9c02c6488a92cc2c47b939bd23ab577e1e7fc9",  // 第 45 步：列表预览记 Reddit 帖子在哪个版块（v0.4.588）
        "af67008bbf881e7f6995a8902c7c852382c81855a2b3168ef7eb7addf78569aa",  // 第 46 步：电脑上的文件叫什么、多大（v0.4.643）
        "b1259b007f269002cb925410f9f852a110cebf762ac55b2cd230ab5e475e7009",  // 第 47 步：备份里哪一刻起坏了、在各个位置最后看到它是什么时候（v0.4.661）
        "5d5388e59c6d25f5c159b02745f79b9627342da898524af1f4f7993ab99511bb",  // 第 48 步：知识库拆出来的条目、知识树、一回一回的改动（v0.4.719）
        "d78d5294edcf9302c84bb3c9bdef2b407df1dfce32e5ada5c0ce6b0003903b6c",  // 第 49 步：拆的队伍（v0.4.722）
        "0f341d4ec7b8a7e9e61c255a307086e804bb70ae280e6bce32a6c71b7ea3dfc8",  // 第 50 步：写没写进正文、照着写的正文一起退（v0.4.724）
        "6eeb0a8d4bc2954710b74005d41d5e5d86a1cecf4836a1ec0ecab1505778c1c3",  // 第 51 步：没归进知识树、没写成正文的先放着（v0.4.727）
        "0c23bf08f901855d196b1e9b92f8f97aa22e764e707689b98afdc4b2d755315f",  // 第 52 步：知识库问 AI 花了多少的账本（v0.4.745）
        "6275d3f042fb51d4a2542b26b3b8824c8457eb59ad58523957a174eaa67cab18",  // 第 53 步：图片、GitHub 各有自己的一套分类（v0.4.758）
        "0386fe98467e73207b8321d7f3bec68f7000f92f751689af700da03cbfde610b",  // 第 54 步：手机发来的 GitHub 项目没收成的原因（v0.4.766）
        "772e21a3d45fad4cdc76964c19e4ed04a413f1a3c10d3977ee3e29e187c177fb",  // 第 55 步：点过星的 GitHub 项目、后来问到的星数（v0.4.768）
        "cb6723dc9ba0754d1a3157731c65ecfb544ac4a45eaf9b2dfff16864ca3a2077",  // 第 56 步：从 HiGitHub 搬来、还没有说明书的项目（v0.4.771）
        "906b253682a24207826d754885f7d5e648d15e33707dcc3627504fabaa5888cd",  // 第 57 步：等着 AI 写介绍的 GitHub 项目（v0.4.772）
        "7ee36994a27060a6e80390259e9e7f1621ba34ece9ce7a58e183949826efdeb6",  // 第 58 步：正在重做的封面（v0.4.777）
        "3c98c8a9c8c5629517dd5e685a95440ea1184c4e1b189cd8483dcda70ba6a897",  // 第 59 步：收件箱名单里别的来路（v0.4.803）
        "d8bdf9804f346f4483821e075e10ce9310dc6743e83d888fe2935ee275ec3b37",  // 第 60 步：归档的项目、在谁的星标名单里（v0.4.805）
        "a5de97517cafad30424a451c5408cfdf74c216b64c3abe8dc3b3b0427cddaf54",  // 第 61 步：用途标签表、待确认的建议（v0.4.806）
        "b70def1da13d93da8c501e1edbccdec4adfdf3e6924817ca8579cb502bc9f809",  // 第 62 步：正在重新整理的项目（v0.4.813）
        "411a8d31b936b951996d953729dde79ec9948b581d8a83d81882ddd9df19285f",  // 第 63 步：停用的分类、跟着星标收的什么时候收好（v0.4.814）
        "d49e81ff37c8bdf152f44b1ace29b1d075c422e6d05b83affd774667cdbfb25f",  // 第 64 步：不给其他 AI 看的收藏（v0.4.823）
        "005d50e2f2a21fdd9e87722d802f10d62572c9b1c84d286f1ba2a8d65d84a022",  // 第 65 步：收藏里原来那句差在哪、整条能信多少（v0.4.829）
        "13377fdc14acdc60ca203441dc09a534e4e3242454dcdeb65b32d8245997bdc2",  // 第 66 步：提示词、它们的分类和图、整理的队伍（提示词第 01 张）
        "a5ad32d775a51a4334384d99314174feef0736578188168f4f2c897f34ab4251",  // 第 67 步：提示词的图裁掉白边以后剩哪一块（提示词第 02 张）
        "50d90b20e8fced6afad3911f971c7433db1c7ca6616b41a77f7d082c8f13c4b8",  // 第 68 步：判断分类时多问的有没有提示词，答了几成（提示词第 05 张）
        "9933b9934922aa8474f766c8ebe646d380144c93c674087a0644b98b8a7e6682",  // 第 69 步：提示词什么时候移到废纸篓的（提示词第 06 张）
        "4fdf842e254c6b4aac6115553ffc360d04bc2b585b57e106127e1e24a6c829b3",  // 第 70 步：从主题的相关资源里移除的条目（v0.4.844）
        "cccb98acaa0640676bd38efee04d61c06932f34408d1d73f858c84260f632124",  // 第 71 步：提示词在哪个合集里（提示词第 07 张）
        "41b6600fc2f5c6fede3325e1432265790325cb661cac3031cc9bb4aedba2128c",  // 第 72 步：选题写没写过（v0.4.846）
        "8c19dc2be9212b2bcc253d1b7762e28c42182817e588f7146c7a4666701d9f05",  // 第 73 步：提示词的中文那份（提示词第 08 张）
        "694cc59cc7b29ebbc62633a5a6669f85f78cd89aaf436adce9f78e8c93b41053",  // 第 74 步：提示词配图：模型说的、拼图里的一格、照第几版配过（v0.4.859）
        "46ce334ce5ff88b51088a3ef3e520a40a0fc7ab9a0e629d8e42ffac00f17089a",  // 第 75 步：提示词多一类「前端」，两张表照原样重建（提示词第 15 张）
        "ef0e35427d1e0d000605a25a0c6e06861bc2dfeac2a8802619c5b7d788d593e2",  // 第 76 步：做一条提示词以前要先做哪几条（提示词第 16 张）
        "188d0bc59297f6f526ed3871273ec440a57558abb62cc06b08175ddd735b32e1",  // 第 77 步：有外文的收藏和提示词，后台自己翻到哪了（待定第 274 张）
        "1a18e50959a2b028624cc705e81e858cc7a7c3bd50f70789d6658fb669100bb2",  // 第 78 步：树上的说法记成三张表，一条能放好几页（知识库第 33 张）
        "db6a3bea7f1ce55b81db46a2f45bb21ffec1b133f49b36bcf49998148aef9c1f",  // 第 79 步：和助手说过的话（助手第 02 张）
        "980cf7f0c97c75dc680b6888246b4c6a2b18b08fb848483a3bc58207fdbf2905",  // 第 80 步：每存一条自己读一遍：读过哪些、写了哪一回、想归在哪（v0.4.890）
        "38b3126282afe256d0e8bc61b1ab514c1087815bb14e2fa4f4a5b1e0725e9a02",  // 第 81 步：一页照表排，最上面的什么时候写过、用户改过一行等着改整句的（v0.4.895）
        "1630ab098cf4faeb360cd2b8ed76b89cb706f6188b8d7d9f3139edb1a3751c32",  // 第 82 步：助手写的报告（v0.4.897）
        "189d418bccf78fb5ba4021aeea41a27dea279a9d4464f03be14b671559f7a940",  // 第 83 步：可能是同一样的两页，凭什么这么觉得（v0.4.898）
        "ba632c1fd03ab4bae1eff51326d30f4f9ced776a99d53898efbd60099f42eb56",  // 第 84 步：自己读收藏花了多少、用户点了要读哪几条（知识库第 39 张）
        "572e09409093e1bdc718a99e8d76b0f947f856604e5c61aa97b370dfed6e2f79",  // 第 85 步：报告改过一段的，改以前的整份（v0.4.905）
        "759dc394c9f39935b9de17874aab3834b30a5ead83a875772058b8662d9d4c6a",  // 第 86 步：助手改过的收藏和分类，一处处撤得回去（v0.4.906）
        "ca4832e84bc309b96daef29d25a8c3c566a2e0b1bf6e6b3d0c18ef258d082517",  // 第 87 步：指着几处写的标注，照着重做以前什么样（v0.4.915）
        "04efd20b9cf3cd649a5f0611febb59bc37002dbee19981de20a90c0651681e26",  // 第 88 步：每日检查列的，点了不改的（v0.4.929）
        "fd8a010b5ef3fbd4d64484bbd7224c5536b2f9c1e90578a304942f150c7457bb",  // 第 89 步：助手替他点的几样，备好没点的也留着（v0.4.941）
        "31a7e3bc3f17a35cb0e6fbe325ca6f5d43ee3d1fa3df606ce89e97c5c320432a",  // 第 90 步：助手上网见过的网页（v0.4.944）
        "c0b9dc718d9c50662ef8dc0ff5dce65270d618d369624a41bbabebb3010971bf",  // 第 91 步：「存到知识库」摆出来的一屏、每一回整理的选择（v0.4.952）
        "14d6757faab4e74a25f49b0311b706d09fafa5b5def8fd5b06907fd992b0aa0a",  // 第 92 步：等着认图里的字的收藏
        "b0ed54111da41c7213e4477eb3df45e3bf9b31c18dddc63bf7d0b469b8bdf3be",  // 第 93 步：「存到知识库」聊的是哪一回、给了哪几句回话，AI 自己补的说法记一笔
    ]

    @Test("发出去的结构步骤一字不改，只往后加") func migrationsOnlyGrow() {
        let fingerprints = CoreDatabase.migrations.map { step in
            SHA256.hash(data: Data(step.utf8)).map { String(format: "%02x", $0) }.joined()
        }
        #expect(fingerprints.count >= Self.shipped.count, "不许删已经发出去的结构步骤")
        for (index, expected) in Self.shipped.enumerated() where index < fingerprints.count {
            #expect(fingerprints[index] == expected, "第 \(index + 1) 步已经发出去了，不能改（现在的指纹 \(fingerprints[index])）；要改结构在末尾加一步")
        }
        #expect(fingerprints.count == Self.shipped.count, "新加了结构步骤：把它的指纹 \(fingerprints.dropFirst(Self.shipped.count)) 加进 shipped 末尾")
    }

    @Test("旧核心库按顺序升级，原收藏、待补全和阅读状态照旧", arguments: [3, 4])
    func upgrade(version: Int) async throws {
        let root = TestTemp.root.appending(path: "himind-upgrade-test-\(UUID().uuidString)")
        let folder = root.appending(path: "数据库")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let old = try SQLite(path: folder.appending(path: CoreDatabase.fileName).path)
            for migration in CoreDatabase.migrations.prefix(version) { try old.script(migration) }
            try old.script("PRAGMA user_version = \(version)")
            try old.execute("""
                INSERT INTO items (source, source_id, url, author_id, author_handle, published_at, saved_at, updated_at, folder, read_state, lead)
                VALUES ('x', '100', 'https://x.com/tester/status/100', 'u-tester', 'tester',
                        '2026-10-22T08:00:00Z', '2026-11-10T01:00:00Z', '2026-11-10T01:00:00Z', '收藏/X/@tester/旧收藏', 'read', '原来的正文')
                """)
            if version == 4 {  // 只有链接的半截推文：和真库里的一样有成员记录、有文件夹
                try old.execute("UPDATE items SET needs_completion = 1")
                try old.execute("INSERT INTO item_members (item_id, member_id) VALUES (1, '100')")
                try FileManager.default.createDirectory(at: root.appending(path: "收藏/X/@tester/旧收藏"), withIntermediateDirectories: true)
            }
        }
        let agent = try await TestAgent.start(library: root)
        defer { agent.stop() }
        if version == 4 {
            // 只有链接的半截推文（公众号这条线第 17 张，第 40 步）：链接搬进收件箱，那一条放进废纸篓、不删，以后存下整条时拿回来补全
            #expect(try await agent.get("/v1/items").body["total"].int == 0, "防：X 的列表里还留着半截的行")
            let waiting = try await agent.get(PhoneAPI.waiting).body["links"].array ?? []
            #expect(waiting.map { [$0["source"].string, $0["url"].string, $0["received_at"].string] }
                    == [["x", "https://x.com/tester/status/100", "2026-11-10T01:00:00Z"]], "按原来存的时候排")
            #expect(try agent.rows("SELECT trashed_at IS NOT NULL FROM items") == [[.integer(1)]])
            let reply = try await agent.post("/v1/collect", FakeTweets.collect(root: "100", [FakeTweets.tweet("100", text: "电脑上存的全文")]))
            #expect(reply.body["status"].string == "updated", "存下整条：从废纸篓拿回来，在原处补全（防：另起一条，原来的阅读状态、文件夹丢了）")
            #expect(try await agent.get("/v1/items").body["items"].array?.first?["lead"].string == "电脑上存的全文")
            #expect(try await agent.get(PhoneAPI.waiting).body["links"].array?.isEmpty == true)
            #expect(try agent.rows("SELECT COUNT(*) FROM items WHERE trashed_at IS NULL AND needs_completion = 0") == [[.integer(1)]])
        } else {
            let item = try #require(try await agent.get("/v1/items").body["items"].array?.first)
            #expect(item["lead"].string == "原来的正文")
            #expect(item["needs_completion"] == .bool(false))
        }
        #expect(try agent.items().first?["read_state"] == .text("read"))
        #expect(try agent.items().first?["folder"] == .text("收藏/X/@tester/旧收藏"))
        #expect(try agent.rows("PRAGMA user_version").first?.first == .integer(Int64(CoreDatabase.migrations.count)))
    }
}
