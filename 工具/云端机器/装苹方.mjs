// GitHub 的 Mac 没有苹方：中文落到系统界面自带的那份字体上，比真的宽 1～2%，换行、对齐、居中的检查跟着不准。
// 从苹果自己的字体下载地址拿一份（地址、校验值是 macOS 字体目录 com_apple_MobileAsset_Font8 里写着的），放进系统放它的地方。
// 只在 GitHub 的机器上跑：它往系统字体目录里写东西，别处一进来就退。
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";

if (process.env.GITHUB_ACTIONS !== "true") throw new Error("只在 GitHub 的机器上跑：它往系统字体目录里装字体。");

const id = "3e99191bcfad76a1b28ab8410e037db50a26d721";
const url = `https://updates.cdn-apple.com/2025/mobileassets/072-04650/9FABB3FE-D4A6-4563-8CCE-20B5E692A0C9/com_apple_MobileAsset_Font8/${id}.zip`;
const sha1 = "8b85010759d49d3e06b66d73df2a7ff52510ab74";
const target = `/System/Library/AssetsV2/com_apple_MobileAsset_Font8/${id}.asset`;
const sameFile = (bytes) => createHash("sha1").update(bytes).digest("hex") === sha1;

// 工作流用缓存存着的那一份（HIMIND_PINGFANG 写着放哪）：有就不下
const kept = process.env.HIMIND_PINGFANG;
let bytes = kept && existsSync(kept) ? readFileSync(kept) : null;
if (bytes && !sameFile(bytes)) bytes = null;
for (let attempt = 1; !bytes; attempt++) {
  try {
    const answer = await fetch(url, { signal: AbortSignal.timeout(120_000) });
    if (!answer.ok) throw new Error(`状态 ${answer.status}`);
    const got = Buffer.from(await answer.arrayBuffer());
    if (!sameFile(got)) throw new Error("和记下的校验值不一致");
    bytes = got;
  } catch (error) {
    if (attempt === 3) throw new Error(`苹方下载没成（试了 3 次，最后一次：${error.message}）。没装上它中文字宽会对不上，检查到此为止。`);
    console.log(`苹方下载第 ${attempt} 次没成（${error.message}），再试。`);
    await new Promise((done) => setTimeout(done, 5000 * attempt));
  }
}
if (kept && !existsSync(kept)) {
  mkdirSync(dirname(kept), { recursive: true });
  writeFileSync(kept, bytes);
}
const work = mkdtempSync(join(tmpdir(), "pingfang-"));
writeFileSync(join(work, "font.zip"), bytes);
execFileSync("unzip", ["-q", join(work, "font.zip"), "-d", join(work, "asset")]);
execFileSync("sudo", ["mkdir", "-p", target]);
execFileSync("sudo", ["cp", "-R", `${join(work, "asset")}/.`, target]);
execFileSync("sudo", ["killall", "fontd"]);
console.log("苹方装好了");
