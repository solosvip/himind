"""视频转文字第 02 张：做测评用的视频（用 macOS 自带的「朗读」念一段已知的文字，配上纯色画面，存成 mp4）。

原文是自己写的，不碰用户的收藏；念的原文就是标准答案，测评时照它算错字率。
每段各做两份：干净的、混进一层杂音的（像在外面录的）。机器念的比真人说话好认，分数会偏高，看结果时记着。

用法：python3 做测试视频.py   （视频、原文写进 ../数据/）
"""
import json
import pathlib
import subprocess

DATA = pathlib.Path(__file__).resolve().parent.parent / "数据"

CLIPS = {
    "中文": ("Tingting", (
        "早上起来先看一眼手机，收藏夹里又多了十几条没来得及看的内容。有的是朋友转来的长文章，有的是一段讲做饭的视频，"
        "还有一条讲怎么整理书桌的短片。以前这些东西存下来就忘了，想找的时候只记得大概说过什么，翻半天也找不到。"
        "后来我养成了一个习惯，每存一条就顺手写一句自己的话，说清楚为什么要存它。这样过几个月再回头看，"
        "很快就能想起当时的想法。不过视频里讲的话还是没法搜，只能从头再看一遍，这是最麻烦的地方。"
        "如果能把视频里说的话自动变成文字，放在收藏下面，想找的时候搜一个词就能跳到那一段，就方便多了。")),
    "英文": ("Samantha", (
        "Most people save far more than they ever read again. A bookmark feels like a promise to come back later, "
        "but later rarely arrives. The trouble is not the saving, it is the finding. When you finally need that one "
        "video about fixing a bicycle chain, you only remember a few words the speaker said, not the title or the date. "
        "A good archive should let you search for those words directly. It should show you the exact moment in the "
        "video where they were spoken, so you can jump straight there instead of watching the whole thing again.")),
    "中英混说": ("Tingting", (
        "今天聊一下我平时怎么用 iPhone 的 Shortcuts 做 automation。比如我在 Safari 里看到一篇好文章，"
        "点一下分享，选我自己做的那个 shortcut，它就会把链接发到 Telegram 的一个 bot，再存进我的 archive。"
        "有人问为什么不直接用 Notion 或者 Obsidian，其实主要是因为我想要一个 local first 的方案，"
        "数据都在自己的 Mac 上，不用担心哪天服务关了。最近我还在试一个 open source 的 speech to text 模型，"
        "看看能不能把视频里的话也转成 text，这样以后 search 起来就方便很多。")),
}


def run(*args):
    subprocess.run(args, check=True, capture_output=True)


def main():
    DATA.mkdir(parents=True, exist_ok=True)
    answers = {}
    for name, (voice, text) in CLIPS.items():
        aiff = DATA / f"{name}.aiff"
        run("say", "-v", voice, "-o", str(aiff), text)
        for kind in ("干净", "杂音"):
            mp4 = DATA / f"{name}-{kind}.mp4"
            if kind == "干净":
                audio = ["-i", str(aiff)]
                mix = ["-map", "0:v", "-map", "1:a"]
            else:
                # 粉红噪声压低 25 分贝，和说话声混在一起
                audio = ["-i", str(aiff), "-f", "lavfi", "-i", "anoisesrc=color=pink:amplitude=0.06:sample_rate=22050"]
                mix = ["-filter_complex", "[1:a][2:a]amix=inputs=2:duration=first:normalize=0[a]", "-map", "0:v", "-map", "[a]"]
            run("ffmpeg", "-y", "-f", "lavfi", "-i", "color=c=gray:s=640x360:r=25", *audio, *mix,
                "-shortest", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "96k", str(mp4))
            answers[mp4.name] = {"language": "English" if name == "英文" else "Chinese", "text": text}
        aiff.unlink()
    # 一段长的：三段干净的接起来再重复两遍（约 6 分钟），看长视频转得多快、分段时间准不准
    parts = [DATA / f"{n}-干净.mp4" for n in CLIPS] * 2
    listing = DATA / "拼接.txt"
    listing.write_text("".join(f"file '{p}'\n" for p in parts), encoding="utf-8")
    run("ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(listing), "-c", "copy", str(DATA / "长视频-干净.mp4"))
    listing.unlink()
    answers["长视频-干净.mp4"] = {"language": None, "text": "".join(CLIPS[n][1] for n in CLIPS) * 2}
    (DATA / "标准答案.json").write_text(json.dumps(answers, ensure_ascii=False, indent=1), encoding="utf-8")
    for mp4 in sorted(DATA.glob("*.mp4")):
        seconds = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(mp4)],
                                 capture_output=True, text=True).stdout.strip()
        print(f"{mp4.name}\t{float(seconds):.1f} 秒")


if __name__ == "__main__":
    main()
