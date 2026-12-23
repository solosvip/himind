"""视频转文字第 02 张，真人说话的视频（2026-11-25）：用户定了只用 Qwen3-ASR 1.7B，在它上面优化。比五组：
- 学 Whisper 的防复读：正常段不加「少重复」，转完发现某段复读了（转出的字压缩得特别小，或顶到上限），只把那段加上少重复重转；
- 告诉它视频讲什么（system_prompt：标题、频道，himind 保存时手里就有）；
- 几段一起转（batch_size）快不快；
- 不告诉语言时会不会又把中文翻成英文；
- 对照：所有段都加少重复 1.05。
标准答案仍是人工字幕（删过口头禅、旧片段、歌，英文翻成了中文），所以只看「听错的」（替换）和英文词、专有名词认没认对，不看总错字率。
先跑一遍 真人视频-比两个模型.py（它抽出 ../结果/声音/<名字>.wav）。
用法：../.venv/bin/python -I 真人视频-优化1.7B.py <名字>   （结果写 ../结果/真人-<名字>-优化.json）
"""
import difflib
import json
import os
import pathlib
import re
import subprocess
import sys
import time
import zlib

import numpy as np

os.environ["HF_HUB_OFFLINE"] = "1"
ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "脚本"))  # -I 不自动加脚本所在目录
from 跑Qwen3ASR import peak, reset_peak, tokens  # noqa: E402
from mlx_audio.stt import load  # noqa: E402

name = sys.argv[1]
MODEL = "mlx-community/Qwen3-ASR-1.7B-8bit"
CAP = 400  # 30 秒一段最多出多少个字词单位
SR = 16000

wav_path = ROOT / "结果" / "声音" / f"{name}.wav"
# 「告诉它视频讲什么」用的：标题、频道这些 himind 保存时手里就有的，放本机 ../数据/真人/<名字>.上下文.txt（不进仓库）
CONTEXT = (ROOT / "数据" / "真人" / f"{name}.上下文.txt").read_text(encoding="utf-8").strip()
# 要数认没认对的专有名词，一行一个，放本机 ../数据/真人/<名字>.专有名词.txt（不进仓库；没有就不数）
names_file = ROOT / "数据" / "真人" / f"{name}.专有名词.txt"
NAMES = [w.strip() for w in names_file.read_text(encoding="utf-8").splitlines() if w.strip()] if names_file.exists() else []
vtt = next((ROOT / "数据" / "真人").glob(f"{name}*.vtt"))
raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(wav_path), "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"],
                     capture_output=True, check=True).stdout
audio = np.frombuffer(raw, dtype=np.float32).copy()
seconds = len(audio) / SR

cues, last = [], None
for line in vtt.read_text(encoding="utf-8").splitlines():
    if "-->" in line or not line.strip() or line.startswith(("WEBVTT", "Kind:", "Language:")):
        continue
    text = re.sub(r"<[^>]+>", "", line).strip()
    if text != last:
        cues.append(text)
        last = text
ref = tokens("".join(cues))
ref_english = [t for t in ref if re.fullmatch(r"[a-z']+", t)]


def looped(text: str, gen_tokens: int) -> bool:
    data = text.encode("utf-8")
    return gen_tokens >= CAP or (len(data) > 120 and len(data) / len(zlib.compress(data)) > 2.4)


def collapse(text: str) -> str:
    return re.sub(r"(.{1,20}?)\1{3,}", lambda m: m.group(1) if len(m.group(0)) > 30 else m.group(0), text, flags=re.S)


def score(text: str) -> dict:
    hyp = tokens(text)
    count = {"听错": 0, "漏掉": 0, "多出": 0}
    for op, a1, a2, b1, b2 in difflib.SequenceMatcher(None, ref, hyp, autojunk=False).get_opcodes():
        if op == "replace":
            count["听错"] += max(a2 - a1, b2 - b1)
        elif op == "delete":
            count["漏掉"] += a2 - a1
        elif op == "insert":
            count["多出"] += b2 - b1
    hyp_set = set(hyp)
    count["字幕里的英文词认出几个"] = f"{sum(1 for w in set(ref_english) if w in hyp_set)}/{len(set(ref_english))}"
    count["专有名词出现几回"] = {w: text.count(w) for w in NAMES}
    count["转出字数"] = len(hyp)
    return count


def load_avg() -> str:
    return subprocess.run(["sysctl", "-n", "vm.loadavg"], capture_output=True, text=True).stdout.strip()


t = time.perf_counter()
model = load(MODEL)
print(f"{MODEL} 加载 {time.perf_counter() - t:.1f} 秒；{seconds / 60:.1f} 分钟；字幕 {len(ref)} 字，英文词 {len(set(ref_english))} 个")

RUNS = [
    ("1 防复读（只重转复读的段）", {"language": "Chinese"}, True),
    ("2 防复读＋告诉它视频讲什么", {"language": "Chinese", "system_prompt": CONTEXT}, True),
    ("3 同 2，四段一起转", {"language": "Chinese", "system_prompt": CONTEXT, "batch_size": 4}, True),
    ("4 同 2，不告诉语言", {"system_prompt": CONTEXT}, True),
    ("5 对照：所有段都加少重复 1.05＋告诉它视频讲什么", {"language": "Chinese", "system_prompt": CONTEXT, "repetition_penalty": 1.05}, False),
]
report = {"模型": MODEL, "视频": f"{name}.mp4", "时长秒": round(seconds, 1), "每段最多": CAP, "上下文": CONTEXT, "结果": []}
for label, opts, retry in RUNS:
    reset_peak()
    t = time.perf_counter()
    result = model.generate(audio, chunk_duration=30.0, max_tokens=CAP, **opts)
    first = time.perf_counter() - t
    segs = [dict(s) for s in (result.segments or [])]
    redo = []
    if retry:
        for s in segs:
            gen = len(model._tokenizer.encode(s["text"]))
            if looped(s["text"], gen):
                piece = audio[int(s["start"] * SR):int(s["end"] * SR)]
                again = model.generate(piece, chunk_duration=60.0, max_tokens=CAP, repetition_penalty=1.1,
                                       **{k: v for k, v in opts.items() if k != "batch_size"})
                redo.append({"开始": round(s["start"], 1), "原来": s["text"][:60], "重转": again.text[:60]})
                s["text"] = again.text
    spent = time.perf_counter() - t
    text = collapse("".join(s["text"] for s in segs))
    row = {"做法": label, **score(text), "重转了几段": len(redo), "重转的": redo,
           "转了几秒": round(spent, 1), "其中第一遍几秒": round(first, 1), "一分钟要几秒": round(spent / seconds * 60, 2),
           "最高显存GB": round(peak(), 2), "机器负载": load_avg(), "转出来的": text,
           "分段": [{"开始": round(s["start"], 1), "结束": round(s["end"], 1), "文字": s["text"]} for s in segs]}
    report["结果"].append(row)
    print(f"{label}\t听错 {row['听错']}\t漏 {row['漏掉']}\t多 {row['多出']}\t英文词 {row['字幕里的英文词认出几个']}\t专有名词 {row['专有名词出现几回']}\t"
          f"重转 {len(redo)} 段\t{spent:.0f} 秒（一分钟 {row['一分钟要几秒']} 秒）\t显存 {row['最高显存GB']} GB\t负载 {row['机器负载']}")

print("字幕里专有名词出现几回：", {w: "".join(cues).count(w) for w in NAMES})
out = ROOT / "结果" / f"真人-{name}-优化.json"
out.write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
print(f"写进 {out}")
