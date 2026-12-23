"""视频转文字第 02 张：拿 ../数据/ 里的测试视频考阿里的 Qwen3-ASR（mlx-community 转好的 MLX 版：0.6B 4 位、1.7B 8 位）。

每段视频先照 himind 会做的那样抽成 16k 单声道的声音，再转文字；量：
- 错字率：中文一个字算一个、英文一个词算一个，标点、空格、大小写不算（照原文算替换、漏掉、多出来的）；
- 多快：转一段要几秒、一分钟的视频要几秒（不算第一次加载模型）；
- 多占内存：MLX 用到的最高显存（苹果芯片上就是内存），和整个进程最多占多少；
- 分段时间：转出来的每一段带不带开始、结束的时间，一段多长。
每段跑两回：不告诉它是什么语言（himind 默认这样，它不知道视频说的哪种话）、告诉它语言。

用法：../.venv/bin/python 跑Qwen3ASR.py [模型]   （模型默认 mlx-community/Qwen3-ASR-0.6B-4bit，要先下到本机；结果写进 ../结果/<模型名>.json）
下模型：../.venv/bin/hf download <模型>
"""
import json
import os
import pathlib
import re
import resource
import subprocess
import sys
import time

os.environ.setdefault("HF_HUB_OFFLINE", "1")  # 只用本机已有的模型，不上网

import mlx.core as mx  # noqa: E402
from mlx_audio.stt import load  # noqa: E402

HERE = pathlib.Path(__file__).resolve().parent.parent
DATA, OUT = HERE / "数据", HERE / "结果"
MODEL = sys.argv[1] if len(sys.argv) > 1 else "mlx-community/Qwen3-ASR-0.6B-4bit"


def tokens(text: str) -> list[str]:
    return re.findall(r"[一-鿿]|[a-z0-9']+", text.lower())


def errors(ref: list[str], hyp: list[str]) -> int:
    row = list(range(len(hyp) + 1))
    for i, r in enumerate(ref, 1):
        prev, row[0] = row[0], i
        for j, h in enumerate(hyp, 1):
            prev, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, prev + (r != h))
    return row[-1]


def peak() -> float:
    get = getattr(mx, "get_peak_memory", None) or mx.metal.get_peak_memory
    return get() / 1e9


def reset_peak():
    (getattr(mx, "reset_peak_memory", None) or mx.metal.reset_peak_memory)()


def wav_of(mp4: pathlib.Path) -> pathlib.Path:
    wav = OUT / "声音" / (mp4.stem + ".wav")
    wav.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-y", "-i", str(mp4), "-vn", "-ac", "1", "-ar", "16000", str(wav)], check=True, capture_output=True)
    return wav


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    answers = json.loads((DATA / "标准答案.json").read_text(encoding="utf-8"))
    t0 = time.perf_counter()
    model = load(MODEL)
    load_s = time.perf_counter() - t0
    rows = []
    for name, answer in answers.items():
        wav = wav_of(DATA / name)
        seconds = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(wav)],
                                       capture_output=True, text=True).stdout)
        for hint in (None, answer["language"]):
            if hint is None and rows and rows[-1]["视频"] == name and rows[-1]["告诉它语言"] is None:
                continue
            if hint is None and answer["language"] is None and any(r["视频"] == name for r in rows):
                continue
            reset_peak()
            t = time.perf_counter()
            result = model.generate(str(wav), language=hint) if hint else model.generate(str(wav))
            spent = time.perf_counter() - t
            ref, hyp = tokens(answer["text"]), tokens(result.text)
            segs = [{"开始": round(s["start"], 1), "结束": round(s["end"], 1), "文字": s["text"]} for s in (result.segments or [])]
            rows.append({
                "视频": name, "告诉它语言": hint, "时长秒": round(seconds, 1),
                "错字率": round(errors(ref, hyp) / len(ref), 4), "原文字数": len(ref),
                "转了几秒": round(spent, 2), "一分钟要几秒": round(spent / seconds * 60, 2),
                "最高显存GB": round(peak(), 2), "分段数": len(segs),
                "转出来的": result.text, "分段": segs,
            })
            print(f"{name}\t语言={hint or '自动'}\t错字率 {rows[-1]['错字率']:.1%}\t{spent:.1f} 秒\t分段 {len(segs)}")
    # 长视频切成几段转：默认一段最长 20 分钟，4 分多钟一整段送进去会漏掉将近一半（2026-11-24 量的）。
    # 切开以后每段有自己的开始时间，就是 himind 要的 [01:05] 那种时间戳
    long_name = "长视频-干净.mp4"
    wav = OUT / "声音" / "长视频-干净.wav"
    seconds = next(r["时长秒"] for r in rows if r["视频"] == long_name)
    # 再加一组告诉它是中文（2026-11-25 加的）：1.7B 不告诉语言时，把英文为主那一段里夹着的中文直接翻成了英文
    for chunk, hint in ((15, None), (30, None), (60, None), (30, "Chinese")):
        reset_peak()
        t = time.perf_counter()
        result = model.generate(str(wav), chunk_duration=float(chunk), **({"language": hint} if hint else {}))
        spent = time.perf_counter() - t
        ref, hyp = tokens(answers[long_name]["text"]), tokens(result.text)
        segs = [{"开始": round(s["start"], 1), "结束": round(s["end"], 1), "文字": s["text"]} for s in (result.segments or [])]
        rows.append({
            "视频": long_name, "告诉它语言": hint, "切成几秒一段": chunk, "时长秒": seconds,
            "错字率": round(errors(ref, hyp) / len(ref), 4), "原文字数": len(ref),
            "转了几秒": round(spent, 2), "一分钟要几秒": round(spent / seconds * 60, 2),
            "最高显存GB": round(peak(), 2), "分段数": len(segs), "转出来的": result.text, "分段": segs,
        })
        print(f"{long_name}\t{chunk} 秒一段\t语言={hint or '自动'}\t错字率 {rows[-1]['错字率']:.1%}\t{spent:.1f} 秒\t分段 {len(segs)}")
    report = {
        "模型": MODEL, "第一次加载秒": round(load_s, 1),
        "进程最多占内存GB": round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e9, 2),
        "结果": rows,
    }
    (OUT / (MODEL.split("/")[-1] + ".json")).write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"加载 {load_s:.1f} 秒；进程最多占 {report['进程最多占内存GB']} GB")


if __name__ == "__main__":
    main()
