// 导出图标 —— 把 工具/图标名单.tsv 里列的 SF Symbols（苹果系统自带的图标）导出成 SVG 路径，生成正式版网页的 web/src/icons/lib/symbols.ts
// （原来生成的是 新原型/图标.js；新原型停在定稿时的样子、不再改（docs/adr/0010），那份留着不动）
//
// 工具/分类图标名单.tsv 里列的是另一批：给用户的分类挑图标用，照同样的办法导出成 web/src/icons/lib/categorySymbols.ts（形状）和 categoryIconList.ts（分组、关键词），界面用的那份不变。
//
// 怎么跑：在终端里执行  swift 工具/导出图标.swift   （在仓库根目录或别的目录都行；末尾加 -v 会逐个列出自检结果）
// 需要：Mac、macOS 14 以上（用到系统自带的路径合并功能）、装了 Xcode 或「命令行工具」（有 swift 命令）。
// 导出的是本机系统里的那一版 SF Symbols，系统升级后苹果改了图标，重新跑一遍就跟上了。
//
// 它做的四件事：
//   1. 读 工具/图标名单.tsv：每行「名字<TAB>SF Symbol 名<TAB>用在哪」。SF 名写「自画」的是平台标志，
//      用本文件下面「平台标志」那一段手画的图。
//   2. 每个 SF 名：向系统要「点号 100、常规粗细、中号」的那张符号图，取出它的矢量轮廓，换算成以符号图左上角为原点、
//      单位是「点号 100 时的点」的坐标（符号图的宽高含苹果留的对齐边距，和系统里摆图标的规矩一致）。
//   3. 自检：让系统自己把同一张符号图画成位图，再把导出的路径也画成位图，逐像素对比；差得多就报错、不写文件。
//   4. 写 web/src/icons/lib/symbols.ts（那个文件别手改，改了下次生成会被覆盖）。
//
// 为什么不走「画进 PDF、再用 pdftocairo 转 SVG」：试过，系统把 SF 符号画进 PDF 时塞进去的是一张位图（加透明遮罩），
// 不是矢量；SwiftUI 的 ImageRenderer 对简单符号能出矢量，但带「镂空」的（圆底打勾里的勾、两个人之间那道缝）仍是位图遮罩。
// 所以这里直接读符号自带的分层矢量轮廓（系统内部接口 vectorGlyph / monochromeLayers，苹果没公开），
// 按图层顺序合并、把「橡皮擦」图层减掉，得到一条干净的轮廓。系统升级后这个内部接口万一变了，脚本会报错停下，不会悄悄出错。

import AppKit

// ───────────────────────── 平台标志（手画的，在这里改） ─────────────────────────
// 按 24×24 的格子画的描边图：默认不填充、描边是当前文字颜色、圆头圆角；要实心的部分自己写 fill="currentColor" stroke="none"。
// 改完重新跑本脚本，web/src/icons/lib/symbols.ts 会跟着更新。名单里 SF 名一栏写「自画」的名字必须在这里有。
let logos: [(String, String)] = [
  ("x", #"<path d="M4.2 4h4.2l3.9 5.4L17 4h2.1l-5.8 6.7L20 20h-4.2l-4.2-5.8L6.4 20H4.3l6.3-7.2z" fill="currentColor" stroke="none"/>"#),
  ("wechat", #"<path d="M9.6 5C6 5 3.4 7.3 3.4 10.1c0 1.6.9 3 2.3 3.9l-.5 1.9 2.3-1.2c.6.2 1.3.3 2.1.3"/><path d="M15 9.6c3 0 5.6 2 5.6 4.5 0 1.3-.7 2.5-1.8 3.3l.4 1.7-2-1c-.7.2-1.4.3-2.2.3-3.1 0-5.6-2-5.6-4.3 0-2.5 2.5-4.5 5.6-4.5z"/>"#),
  // 小绿书（公众号这条线第 19 张）：微信没给它单独的标志，用一本翻开的书（2026-12-15 用户在三种小样里挑的）；
  // 当时只手改了生成的 symbols.ts、没写进这里，重新导出会把它丢掉（Reddit这条线第 02 张加图标时发现，补回这里）
  ("wxnote", #"<path d="M12 6.8c-1.9-1.4-4.4-2.1-7.6-2.1v13.1c3.2 0 5.7.7 7.6 2.1 1.9-1.4 4.4-2.1 7.6-2.1V4.7c-3.2 0-5.7.7-7.6 2.1z"/>"#
             + #"<path d="M12 6.8v13.1"/>"#),
  ("redbook", #"<rect x="4" y="4" width="16" height="16" rx="4.5"/><path d="M8.5 9.5h7M8.5 12.5h7M8.5 15.5h4"/>"#),
  ("reddit", #"<ellipse cx="12" cy="14.2" rx="7.6" ry="5.3"/><circle cx="5.2" cy="10.4" r="1.7"/><circle cx="18.8" cy="10.4" r="1.7"/><circle cx="9.4" cy="13.6" r="1" fill="currentColor" stroke="none"/><circle cx="14.6" cy="13.6" r="1" fill="currentColor" stroke="none"/><path d="M9.6 16.5c1.5.8 3.3.8 4.8 0M12 8.9l1.1-4.4 3.5.9"/><circle cx="18" cy="5.3" r="1.3"/>"#),
  ("instagram", #"<rect x="4" y="4" width="16" height="16" rx="4.8"/><circle cx="12" cy="12" r="3.7"/><circle cx="16.8" cy="7.2" r="1" fill="currentColor" stroke="none"/>"#),
  ("douyin", #"<path d="M12.6 3.8v10.9a3.4 3.4 0 1 1-3.4-3.4"/><path d="M12.6 3.8c.4 2.7 2.2 4.5 5 4.8"/>"#),
  ("bilibili", #"<rect x="3.5" y="7" width="17" height="12.5" rx="3.2"/><path d="M8.2 3.8l2.4 3M15.8 3.8l-2.4 3M9 11.8v2M15 11.8v2"/>"#),
  // 静音：SF 的 speaker.slash 导不准（斜线那道缝是镂空的），照喇叭的样子画一个带叉的
  ("volumeOff", #"<path d="M4 9.7h3.3l4.5-3.6v11.8l-4.5-3.6H4z"/><path d="M15.6 9.9l4.3 4.3M19.9 9.9l-4.3 4.3"/>"#),
  // ChatGPT：OpenAI 登录按钮用的标识原样（developers.openai.com/assets/siwc/sign-in-buttons/chatgpt-logo-black.svg，21×21 的格子），
  // 挪到 24 格的正中。只用在「使用 ChatGPT 登录」按钮上，不改形状（OpenAI 要求用他们认可的标识）
  ("chatgpt", #"<path transform="translate(1.5 1.5)" d="M11.8102 19.1625C11.2327 19.1625 10.6841 19.0528 10.1643 18.8334C9.64459 18.6139 9.18259 18.3078 8.77834 17.9151C8.33944 18.0653 7.88322 18.1404 7.40967 18.1404C6.63582 18.1404 5.91972 17.9498 5.26137 17.5686C4.60302 17.1875 4.07172 16.6677 3.66747 16.0094C3.27477 15.351 3.07842 14.6176 3.07842 13.8091C3.07842 13.4742 3.12462 13.1103 3.21702 12.7176C2.75502 12.2903 2.39697 11.7994 2.14287 11.245C1.88877 10.679 1.76172 10.09 1.76172 9.47785C1.76172 8.85415 1.89454 8.25355 2.16019 7.67605C2.42584 7.09855 2.79544 6.6019 3.26899 6.1861C3.75409 5.75875 4.31427 5.46422 4.94952 5.30252C5.07657 4.64417 5.34222 4.05512 5.74647 3.53537C6.16227 3.00407 6.67047 2.58827 7.27107 2.28797C7.87167 1.98767 8.51269 1.83752 9.19414 1.83752C9.77164 1.83752 10.3203 1.94725 10.84 2.1667C11.3598 2.38615 11.8218 2.69222 12.226 3.08492C12.6649 2.93477 13.1211 2.8597 13.5947 2.8597C14.3685 2.8597 15.0846 3.05027 15.743 3.43142C16.4013 3.81257 16.9269 4.33232 17.3196 4.99067C17.7238 5.64902 17.9259 6.38245 17.9259 7.19095C17.9259 7.5259 17.8797 7.88973 17.7873 8.28242C18.2493 8.70977 18.6074 9.20643 18.8615 9.77238C19.1156 10.3268 19.2426 10.91 19.2426 11.5222C19.2426 12.1459 19.1098 12.7465 18.8442 13.324C18.5785 13.9015 18.2031 14.4039 17.718 14.8313C17.2445 15.2471 16.6901 15.5358 16.0548 15.6975C15.9278 16.3559 15.6564 16.9449 15.2406 17.4647C14.8363 17.996 14.3339 18.4118 13.7333 18.7121C13.1327 19.0124 12.4917 19.1625 11.8102 19.1625ZM7.53094 16.9969C8.10844 16.9969 8.61087 16.8756 9.03822 16.6331L12.2953 14.762C12.4108 14.6811 12.4686 14.5714 12.4686 14.4328V12.9429L8.27592 15.351C8.02182 15.5012 7.76772 15.5012 7.51362 15.351L4.23919 13.4626C4.23919 13.4973 4.23342 13.5377 4.22187 13.5839C4.22187 13.6301 4.22187 13.6994 4.22187 13.7918C4.22187 14.3808 4.36047 14.9237 4.63767 15.4203C4.92642 15.9054 5.32489 16.2866 5.83309 16.5638C6.34129 16.8525 6.90724 16.9969 7.53094 16.9969ZM7.70419 14.1729C7.77349 14.2076 7.83702 14.2249 7.89477 14.2249C7.95252 14.2249 8.01027 14.2076 8.06802 14.1729L9.36739 13.4279L5.19207 11.0024C4.93797 10.8523 4.81092 10.6271 4.81092 10.3268V6.56725C4.23342 6.82135 3.77142 7.21405 3.42492 7.74535C3.07842 8.2651 2.90517 8.8426 2.90517 9.47785C2.90517 10.0438 3.04954 10.5866 3.33829 11.1064C3.62704 11.6261 4.00242 12.0189 4.46442 12.2845L7.70419 14.1729ZM11.8102 18.0191C12.4224 18.0191 12.9768 17.8805 13.4734 17.6033C13.9701 17.3261 14.3628 16.9449 14.6515 16.4598C14.9403 15.9747 15.0846 15.4319 15.0846 14.8313V11.0891C15.0846 10.9505 15.0269 10.8465 14.9114 10.7772L13.5947 10.0149V14.8486C13.5947 15.1489 13.4676 15.3741 13.2135 15.5243L9.93912 17.4127C10.5051 17.817 11.1288 18.0191 11.8102 18.0191ZM12.4686 11.6781V9.32192L10.5108 8.21312L8.53579 9.32192V11.6781L10.5108 12.7869L12.4686 11.6781ZM7.40967 6.15145C7.40967 5.85115 7.53672 5.62592 7.79082 5.47577L11.0652 3.58735C10.4993 3.1831 9.87559 2.98097 9.19414 2.98097C8.58199 2.98097 8.02759 3.11957 7.53094 3.39677C7.03429 3.67397 6.64159 4.05512 6.35284 4.54022C6.07564 5.02532 5.93704 5.56817 5.93704 6.16878V9.89365C5.93704 10.0323 5.99479 10.142 6.11029 10.2228L7.40967 10.9851V6.15145ZM16.2108 14.4328C16.7883 14.1787 17.2445 13.786 17.5794 13.2547C17.9259 12.7234 18.0992 12.1459 18.0992 11.5222C18.0992 10.9562 17.9548 10.4134 17.6661 9.89365C17.3773 9.3739 17.0019 8.9812 16.5399 8.71555L13.3002 6.84445C13.2309 6.79825 13.1673 6.78092 13.1096 6.79248C13.0518 6.79248 12.9941 6.8098 12.9363 6.84445L11.637 7.5721L15.8296 10.0149C15.9567 10.0842 16.0491 10.1766 16.1068 10.2921C16.1761 10.3961 16.2108 10.5231 16.2108 10.6733V14.4328ZM12.7284 5.6317C12.9825 5.47 13.2366 5.47 13.4907 5.6317L16.7825 7.55477C16.7825 7.47393 16.7825 7.36997 16.7825 7.24292C16.7825 6.68852 16.6439 6.163 16.3667 5.66635C16.101 5.15815 15.7141 4.7539 15.2059 4.4536C14.7093 4.1533 14.1318 4.00315 13.4734 4.00315C12.8959 4.00315 12.3935 4.12442 11.9661 4.36697L8.70904 6.23808C8.59354 6.31892 8.53579 6.42865 8.53579 6.56725V8.0572L12.7284 5.6317Z" fill="currentColor" stroke="none"/>"#),  // 行宽例外：OpenAI 认可的标识路径原样照抄，拆不开
  ("youtube", #"<rect x="2.8" y="5.8" width="18.4" height="12.4" rx="4.2"/><path d="M10.2 9.4l4.6 2.6-4.6 2.6z" fill="currentColor" stroke="none"/>"#),
  ("github", #"<path d="M9 19c-4.3 1.4-4.3-2.5-6-3m12 5v-3.5c0-1 .1-1.4-.5-2 2.8-.3 5.5-1.4 5.5-6a4.6 4.6 0 00-1.3-3.2"#
             + #" 4.2 4.2 0 00-.1-3.2s-1.1-.3-3.5 1.3a12.3 12.3 0 00-6.2 0C6.5 2.8 5.4 3.1 5.4 3.1a4.2 4.2 0 00-.1 3.2"#
             + #"A4.6 4.6 0 004 9.5c0 4.6 2.7 5.7 5.5 6-.6.6-.6 1.2-.5 2V21"/>"#),
  // 知识树：定稿里那片银杏叶（左栏「知识树」那一行）
  ("ginkgo", #"<g transform="translate(12 20.8) scale(1.36)" stroke-width="1.12">"#
             + #"<path d="M0 -4.6C-.8 -6.3 -2.8 -7.7 -6 -8.2C-6.3 -9.8 -5.3 -11.2 -4 -11.7C-2.8 -12.9 -1.3 -13 -.6 -12.5L0 -10.4L.6 -12.5"#
             + #"C1.3 -13 2.8 -12.9 4 -11.7C5.3 -11.2 6.3 -9.8 6 -8.2C2.8 -7.7 .8 -6.3 0 -4.6Z"/>"#
             + #"<path d="M0 -5C.1 -3 -.2 -1.5 -1 -.2"/></g>"#),
  // 知识库「工具」这个方向：定稿里是一只工具箱
  ("toolbox", #"<path d="M4.5 8.5h15v10h-15z"/>"#
             + #"<path d="M9 8.5V6.2c0-.7.5-1.2 1.2-1.2h3.6c.7 0 1.2.5 1.2 1.2v2.3M4.5 13h15M12 11.7v2.6"/>"#),
]
// 平台标志怎么跟 SF 符号一样大：点号 100 时，24 格里的 1 格画成 logoUnit 点。
//   定这个数的比法：SF 的圆形符号（globe）点号 100 时外径 99.6 点、方形符号（square）边长 89.9 点（苹果给方的做了视觉补偿，画得小一点）；
//   手画的圆、圆角方框外径都是 17.75 格（16 格 + 线宽）。按圆对齐是 5.61、按方对齐是 5.06，平台标志多是圆角方框，取中间偏方的 5.3。
let logoUnit = 5.3
// 平台标志的线宽（格）：SF 常规粗细的线点号 100 时约 8 点（circle 8.3、square 7.9），8 ÷ 5.3 ≈ 1.5 格。原来手画时是 1.75。
let logoStroke = 1.5

// ───────────────────────── 下面一般不用改 ─────────────────────────

struct Fail: Error { let msg: String }

let toolDir = URL(fileURLWithPath: #filePath).standardizedFileURL.deletingLastPathComponent()
let listURL = toolDir.appendingPathComponent("图标名单.tsv")
let outURL = toolDir.deletingLastPathComponent().appendingPathComponent("web/src/icons/lib/symbols.ts")
let symbolConfig = NSImage.SymbolConfiguration(pointSize: 100, weight: .regular, scale: .medium)

// 自检用：画成位图时的倍数，和容差（差异像素占图标笔画像素的比例，超过就报错）
let checkScale = 2.0
let checkLimit = 0.005

// ── 读名单
struct Row { let name: String; let sf: String; let note: String }
func readList() throws -> [Row] {
  guard let text = try? String(contentsOf: listURL, encoding: .utf8) else { throw Fail(msg: "读不到 \(listURL.path)") }
  var rows: [Row] = [], seen = Set<String>()
  for (i, raw) in text.components(separatedBy: .newlines).enumerated() {
    let line = raw.trimmingCharacters(in: .whitespaces)
    if line.isEmpty || line.hasPrefix("#") { continue }
    let cols = raw.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
    if cols.first == "名字" { continue }   // 表头
    guard cols.count >= 2, !cols[0].isEmpty, !cols[1].isEmpty else { throw Fail(msg: "名单第 \(i + 1) 行要有「名字<TAB>SF 名<TAB>说明」三栏：\(raw)") }
    guard cols[0].range(of: "^[A-Za-z][A-Za-z0-9]*$", options: .regularExpression) != nil else { throw Fail(msg: "名单第 \(i + 1) 行的名字只能用英文字母和数字：\(cols[0])") }
    guard seen.insert(cols[0]).inserted else { throw Fail(msg: "名单里「\(cols[0])」出现了两次") }
    rows.append(Row(name: cols[0], sf: cols[1], note: cols.count > 2 ? cols[2] : ""))
  }
  return rows
}

// ── 分类图标的名单（分类图标名单.tsv）：分组、名字、SF 名、关键词（空格隔开，~ 开头的是泛词）
struct CategoryRow { let group: String; let name: String; let sf: String; let words: [String] }
func readCategoryList() throws -> [CategoryRow] {
  let url = toolDir.appendingPathComponent("分类图标名单.tsv")
  guard let text = try? String(contentsOf: url, encoding: .utf8) else { throw Fail(msg: "读不到 \(url.path)") }
  var rows: [CategoryRow] = [], names = Set<String>(), owner: [String: String] = [:]
  for (i, raw) in text.components(separatedBy: .newlines).enumerated() {
    if raw.trimmingCharacters(in: .whitespaces).isEmpty || raw.hasPrefix("#") || raw.hasPrefix("分组\t") { continue }
    let cols = raw.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
    guard cols.count == 4, cols.allSatisfy({ !$0.isEmpty }) else { throw Fail(msg: "分类图标名单第 \(i + 1) 行要有「分组、名字、SF 名、关键词」四栏：\(raw)") }
    guard cols[1].range(of: "^[A-Za-z][A-Za-z0-9]*$", options: .regularExpression) != nil else { throw Fail(msg: "分类图标名单第 \(i + 1) 行的名字只能用英文字母和数字：\(cols[1])") }
    guard names.insert(cols[1]).inserted else { throw Fail(msg: "分类图标名单里「\(cols[1])」出现了两次") }
    let words = cols[3].lowercased().components(separatedBy: " ").filter { !$0.isEmpty }
    for word in words {
      let plain = word.hasPrefix("~") ? String(word.dropFirst()) : word
      if let other = owner[plain] { throw Fail(msg: "分类图标名单里「\(plain)」这个词写在了两个图标上：\(other)、\(cols[1])") }
      owner[plain] = cols[1]
    }
    rows.append(CategoryRow(group: cols[0], name: cols[1], sf: cols[2], words: words))
  }
  return rows
}

// ── 取一个 SF 符号的轮廓：返回符号图的宽高，和换算到「左上角原点、点号 100 的点」后的路径
func outline(_ sf: String) throws -> (NSImage, CGPath) {
  guard let base = NSImage(systemSymbolName: sf, accessibilityDescription: nil) else { throw Fail(msg: "本机系统里没有叫 \(sf) 的 SF Symbol") }
  guard let img = base.withSymbolConfiguration(symbolConfig), let rep = img.representations.first else { throw Fail(msg: "\(sf)：拿不到点号 100 的符号图") }
  // 以下是系统内部接口，每一步都检查，拿不到就报错
  guard rep.responds(to: NSSelectorFromString("vectorGlyph")), let glyph = rep.value(forKey: "vectorGlyph") as AnyObject? else { throw Fail(msg: "\(sf)：系统没给出矢量字形（内部接口 vectorGlyph 变了？）") }
  guard let scale = (glyph.value(forKey: "scale") as? NSNumber)?.doubleValue, scale > 0,
        let rect = (glyph.value(forKey: "alignmentRectUnrounded") as? NSValue)?.rectValue,
        let layers = glyph.value(forKey: "monochromeLayers") as? [AnyObject], !layers.isEmpty else { throw Fail(msg: "\(sf)：读不到字形的尺寸或图层（内部接口变了？）") }
  var acc: CGPath? = nil
  for layer in layers {
    if let subs = layer.value(forKey: "sublayers") as? [AnyObject], !subs.isEmpty { throw Fail(msg: "\(sf)：有嵌套图层，脚本还不会处理") }
    guard let um = layer.perform(NSSelectorFromString("shape")), CFGetTypeID(um.takeUnretainedValue()) == CGPath.typeID else { throw Fail(msg: "\(sf)：图层里没有轮廓（内部接口变了？）") }
    let shape = um.takeUnretainedValue() as! CGPath
    let eraser = (layer.value(forKey: "isEraserLayer") as? Bool) ?? false
    let opacity = (layer.value(forKey: "opacity") as? NSNumber)?.doubleValue ?? 1
    // 图层从下往上叠。「橡皮擦」图层先擦掉它下面那块；不透明度 0 的橡皮擦只擦不画（镂空），其余的擦完再把自己画上（等于直接合并）
    if eraser && opacity == 0 { acc = acc?.subtracting(shape, using: .winding) }
    else if opacity > 0 { acc = acc.map { $0.union(shape, using: .winding) } ?? shape }
  }
  guard let path = acc, !path.isEmpty else { throw Fail(msg: "\(sf)：合并后的轮廓是空的") }
  // 图层坐标：像素（scale 倍）、y 朝下、原点在字形左上角。字形在符号图里的位置（rect）是 y 朝上量的
  var t = CGAffineTransform(a: 1 / scale, b: 0, c: 0, d: 1 / scale, tx: rect.minX, ty: img.size.height - rect.maxY)
  guard let placed = path.copy(using: &t) else { throw Fail(msg: "\(sf)：换算坐标失败") }
  return (img, placed)
}

// ── 路径 → SVG 的 d（保留 2 位小数），同时造一条同样取整过的路径给自检用
func num(_ v: CGFloat) -> String {
  var s = String(format: "%.2f", Double(v))
  while s.hasSuffix("0") { s.removeLast() }
  if s.hasSuffix(".") { s.removeLast() }
  return s == "-0" ? "0" : s
}
func toSVG(_ path: CGPath) -> (String, CGPath) {
  var d = "", out = CGMutablePath()
  func r(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x * 100).rounded() / 100, y: (p.y * 100).rounded() / 100) }
  func pts(_ ps: [CGPoint]) -> String { ps.map { "\(num($0.x)) \(num($0.y))" }.joined(separator: " ") }
  path.applyWithBlock { el in
    let e = el.pointee
    switch e.type {
    case .moveToPoint: let p = r(e.points[0]); d += "M" + pts([p]); out.move(to: p)
    case .addLineToPoint: let p = r(e.points[0]); d += "L" + pts([p]); out.addLine(to: p)
    case .addQuadCurveToPoint: let c = r(e.points[0]), p = r(e.points[1]); d += "Q" + pts([c, p]); out.addQuadCurve(to: p, control: c)
    case .addCurveToPoint: let c1 = r(e.points[0]), c2 = r(e.points[1]), p = r(e.points[2]); d += "C" + pts([c1, c2, p]); out.addCurve(to: p, control1: c1, control2: c2)
    case .closeSubpath: d += "Z"; out.closeSubpath()
    @unknown default: break
    }
  }
  return (d, out)
}

// ── 自检：系统自己画的位图 vs 导出的路径画的位图。允许 1 像素内的错位（取整、对齐像素造成的），超出的像素占比不得超过 checkLimit
func mask(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> [Bool] {
  var buf = [UInt8](repeating: 0, count: w * h * 4)
  buf.withUnsafeMutableBytes { p in
    let ctx = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(ctx)
  }
  return stride(from: 3, to: buf.count, by: 4).map { buf[$0] > 127 }
}
func diffRatio(_ img: NSImage, _ path: CGPath) -> Double {
  let w = Int((img.size.width * checkScale).rounded()), h = Int((img.size.height * checkScale).rounded())
  let ref = mask(w, h) { ctx in
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    ctx.scaleBy(x: checkScale, y: checkScale)
    img.draw(in: NSRect(origin: .zero, size: img.size))
    NSGraphicsContext.restoreGraphicsState()
  }
  let mine = mask(w, h) { ctx in
    ctx.scaleBy(x: checkScale, y: checkScale)
    ctx.translateBy(x: 0, y: img.size.height); ctx.scaleBy(x: 1, y: -1)   // 换成左上角原点、y 朝下，和 SVG 一样
    ctx.addPath(path); ctx.fillPath()   // 非零环绕规则，和 SVG 默认一样
  }
  func near(_ m: [Bool], _ x: Int, _ y: Int) -> Bool {
    for yy in max(0, y - 1)...min(h - 1, y + 1) { for xx in max(0, x - 1)...min(w - 1, x + 1) where m[yy * w + xx] { return true } }
    return false
  }
  var bad = 0, ink = 0
  for y in 0..<h { for x in 0..<w {
    let i = y * w + x
    if ref[i] { ink += 1 }
    if ref[i] && !mine[i] && !near(mine, x, y) { bad += 1 }
    if mine[i] && !ref[i] && !near(ref, x, y) { bad += 1 }
  } }
  return ink == 0 ? 1 : Double(bad) / Double(ink)
}

// ── 生成 symbols.ts（正式版网页的图标数据）
func ts(_ sfRows: [(Row, NSImage, String)], _ logoRows: [Row]) -> String {
  let logoMap = Dictionary(uniqueKeysWithValues: logos)
  var s = #"""
// 图标的形状 —— 这个文件由 工具/导出图标.swift 生成，别手改：改了，下次生成会被覆盖。
// 想换图标、加图标：改 工具/图标名单.tsv（一行一个：名字、SF Symbol 名、用在哪），再在终端里跑  swift 工具/导出图标.swift 。
// 平台标志（X、公众号、小红书这些）是手画的，在 工具/导出图标.swift 开头「平台标志」那一段改，改完同样跑一遍。
// symbols 是 [宽, 高, 轮廓]：点号 100 时的「点」，原点在符号图左上角，宽高含苹果给符号留的对齐边距。
// logos 按 24×24 的格子画；点号 100 时 1 格 = logoUnit 点、线宽 logoStroke 格，和同点号的 SF 符号一样大、一样粗。
// 怎么画成图标见 Icon.tsx。

export const symbols = {

"""#
  for (row, img, d) in sfRows {
    s += "  \(row.name): [\(num(img.size.width)), \(num(img.size.height)), '\(d)'], // \(row.sf)\n"
  }
  s += "} as const satisfies Record<string, readonly [number, number, string]>;\n\nexport const logos = {\n"
  for row in logoRows { s += "  \(row.name): '\(logoMap[row.name]!)',\n" }
  s += "} as const satisfies Record<string, string>;\n\n"
  s += "export const logoUnit = \(num(CGFloat(logoUnit)));\nexport const logoStroke = \(num(CGFloat(logoStroke)));\n"
  return s
}

// ── 生成分类图标的两份：categorySymbols.ts 只放形状，categoryIconList.ts 只放分组和关键词（合在一份超过 500 行，2026-12-05 加到 362 个时拆开）
func categoryTs(_ done: [(CategoryRow, NSImage, String)]) -> String {
  var s = #"""
// 分类图标的形状 —— 这个文件由 工具/导出图标.swift 照 工具/分类图标名单.tsv 生成，别手改：改了，下次生成会被覆盖。
// 形状和 symbols.ts 一样写（[宽, 高, 轮廓]）；名字前面都带 cat-，和界面自己的图标分开。分组和关键词在 categoryIconList.ts。

export const categorySymbols = {

"""#
  for (row, img, d) in done { s += "  'cat-\(row.name)': [\(num(img.size.width)), \(num(img.size.height)), '\(d)'], // \(row.sf)\n" }
  return s + "} as const satisfies Record<string, readonly [number, number, string]>;\n"
}

func categoryListTs(_ done: [(CategoryRow, NSImage, String)]) -> String {
  var s = #"""
// 分类图标的分组和关键词 —— 这个文件由 工具/导出图标.swift 照 工具/分类图标名单.tsv 生成，别手改：改了，下次生成会被覆盖。
// 形状在 categorySymbols.ts。怎么照分类的名字配见 web/src/categories/lib/categoryIcons.ts。

/** 照名单的顺序：哪一组、叫什么、关键词（~ 开头的是泛词） */
export const categoryIconList = [

"""#
  for (row, _, _) in done { s += "  { group: '\(row.group)', name: '\(row.name)', words: [\(row.words.map { "'\($0)'" }.joined(separator: ", "))] },\n" }
  return s + "] as const satisfies readonly { group: string; name: string; words: readonly string[] }[];\n"
}

// ── 主流程（加 -v 会逐个列出自检结果）
let verbose = CommandLine.arguments.contains("-v")
do {
  let rows = try readList()
  let logoNames = Set(logos.map { $0.0 })
  var sfRows: [(Row, NSImage, String)] = [], logoRows: [Row] = [], problems: [String] = [], worst = (-1.0, "")
  for row in rows {
    if row.sf == "自画" {
      if logoNames.contains(row.name) { logoRows.append(row) } else { problems.append("\(row.name)：名单里写「自画」，但 导出图标.swift 的「平台标志」里没有它") }
      continue
    }
    do {
      let (img, path) = try outline(row.sf)
      let (d, rounded) = toSVG(path)
      let ratio = diffRatio(img, rounded)
      if ratio > worst.0 { worst = (ratio, row.name) }
      if verbose { print(String(format: "  %@ %@  差 %.2f%%  轮廓 %d 字", row.name, row.sf, ratio * 100, d.count)) }
      if ratio > checkLimit { problems.append(String(format: "%@（%@）：导出的轮廓和系统画的差了 %.1f%%，超过 %.1f%%", row.name, row.sf, ratio * 100, checkLimit * 100)) }
      sfRows.append((row, img, d))
    } catch let f as Fail { problems.append("\(row.name)：\(f.msg)") }
  }
  var categoryRows: [(CategoryRow, NSImage, String)] = []
  for row in try readCategoryList() {
    do {
      let (img, path) = try outline(row.sf)
      let (d, rounded) = toSVG(path)
      let ratio = diffRatio(img, rounded)
      if ratio > worst.0 { worst = (ratio, row.name) }
      if ratio > checkLimit { problems.append(String(format: "分类图标 %@（%@）：导出的轮廓和系统画的差了 %.1f%%，超过 %.1f%%", row.name, row.sf, ratio * 100, checkLimit * 100)) }
      categoryRows.append((row, img, d))
    } catch let f as Fail { problems.append("分类图标 \(row.name)：\(f.msg)") }
  }
  for n in logoNames.subtracting(logoRows.map { $0.name }) { print("提醒：平台标志 \(n) 没写进名单，不会出现在 symbols.ts 里") }
  if !problems.isEmpty {
    print("两份都没有生成，因为：")
    problems.forEach { print("  · " + $0) }
    exit(1)
  }
  try ts(sfRows, logoRows).write(to: outURL, atomically: true, encoding: .utf8)
  let iconDir = outURL.deletingLastPathComponent()
  try categoryTs(categoryRows).write(to: iconDir.appendingPathComponent("categorySymbols.ts"), atomically: true, encoding: .utf8)
  try categoryListTs(categoryRows).write(to: iconDir.appendingPathComponent("categoryIconList.ts"), atomically: true, encoding: .utf8)
  print("已生成 categorySymbols.ts、categoryIconList.ts：分类图标 \(categoryRows.count) 个。")
  print("已生成 \(outURL.path)：SF 符号 \(sfRows.count) 个、平台标志 \(logoRows.count) 个。")
  print(String(format: "自检：每个 SF 符号都和系统画的逐像素比过，差得最多的是 %@（%.2f%%，上限 %.1f%%）。", worst.1, worst.0 * 100, checkLimit * 100))
} catch let f as Fail {
  print("出错了：" + f.msg); exit(1)
} catch {
  print("出错了：\(error)"); exit(1)
}
