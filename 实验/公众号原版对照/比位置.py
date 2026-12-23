# 比位置（对照.sh 用）：两份「量位置.js」量出来的方框一个一个比，左、上、宽、高差超过半个像素算一处不同。
# 用法：python3 比位置.py <微信的.json> <himind 的.json>；印一行总数，有不同的列出前几处。
# 两边都没显示出来（宽高都是 0）的不算。
# 微信的小部件（视频、视频号卡片……）：里面的不比（himind 里照存的时候的宽度等比缩，和微信自己重排的本来就不一样）；
# 最外面那一层单独比：宽高差在 1 像素以内是微信自己取整、himind 等比缩的差别，不算；超过 1 像素算一处不同（缩错了）。
# 小部件取整的那一点差会让后面的往下挪、包着它的跟着变高：后面的元素「上」、包着它的「高」再多让这么多，
# 不然一个不到 1 像素的差连带报上千处，看不出真问题在哪。
import json
import sys

LIMIT = 0.5
WIDGET_ROUNDING = 1.0
SHOWN = 6


def load(path):
    data = json.loads(open(path, encoding="utf-8").read())
    if "problem" in data:
        sys.exit(f"{path}：{data['problem']}")
    return data


def subtree_end(boxes, i):
    """第 i 个元素里面的最后一个之后的位置（量的时候是从上往下、先外后里排的）"""
    j = i + 1
    while j < len(boxes) and boxes[j][7] > boxes[i][7]:
        j += 1
    return j


live, ours = load(sys.argv[1]), load(sys.argv[2])
a, b = live["boxes"], ours["boxes"]
hidden = lambda box: box[3] == 0 and box[4] == 0
near = lambda p, q, slack=0.0: abs(p - q) <= LIMIT + slack
different, widgets, rounding = [], 0, {}
for i, (x, y) in enumerate(zip(a, b)):
    if x[0] != y[0]:
        different.append((i, x, y, "标签不一样，后面对不上了"))
        break
    if x[6] and not (hidden(x) and hidden(y)):
        off = max(abs(y[3] - x[3]), abs(y[4] - x[4]))
        if off > WIDGET_ROUNDING:
            different.append((i, x, y, f"小部件大小差 {off:.1f} 像素，缩错了"))
        else:
            rounding[i] = abs(y[4] - x[4])
before = 0.0
for i, (x, y) in enumerate(zip(a, b)):
    if x[0] != y[0]:
        break
    if i in rounding:
        before += rounding[i]
    if x[5] or y[5]:
        widgets += 1
        continue
    if hidden(x) and hidden(y):
        continue
    inside = sum(r for j, r in rounding.items() if i < j < subtree_end(a, i))
    if not (near(x[1], y[1]) and near(x[2], y[2], before) and near(x[3], y[3]) and near(x[4], y[4], inside)):
        different.append((i, x, y, ""))
count = "一样多" if len(a) == len(b) else f"不一样多（微信 {len(a)}，himind {len(b)}）"
note = f"，小部件取整差共 {sum(rounding.values()):.1f} 像素（1 像素以内的不算）" if any(rounding.values()) else ""
print(f"  宽 {live['width']}：元素 {len(a)} 个、{count}，小部件里的 {widgets} 个不比{note}，位置或大小不同 {len(different)} 处")
for i, x, y, why in sorted(different)[:SHOWN]:
    print(f"    第 {i} 个 {x[:5]} ⟶ {y[:5]} {why}")
sys.exit(1 if different or len(a) != len(b) else 0)
