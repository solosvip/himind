#!/usr/bin/env python3
"""编 Swift 之前，把编译工具真用得到的那几段先读进内存（只在 GitHub 的 Linux 机器上，2026-12-23）。

刚开的机器硬盘是冷的，编译工具用到哪读到哪，一小块一小块地读，每秒才四五 MB；几十路一起读每秒有一百来 MB。
整个工具链一 GB 多，编一回真用到的只有四五百 MB。整份读要十几秒，轮到编时还没读完，两边抢硬盘；只读用得到的，三四秒读完。
量过（改应用一处，各六台）：整份读 12～17 秒编完，只读用得到的 7～9 秒。

  哪一版          印出这台机器的编译工具是哪一版（照几个大文件有多大算），清单按它存、按它取
  记 <清单>       编完以后叫（先清掉内存里的再编，编完内存里有的就是用到的）。要 sudo：不是自己的文件，系统不让看哪几段在内存里
  读 <清单>       编之前叫。没有清单、机器上的文件和清单里记的对不上，回 1，由叫它的 工具链先读热.sh 改读整份

清单由 合并后备料.yml 自动记：编译工具换了版本才重记一份，不用人管。
清单一行一个文件：路径、文件多大、哪几段（从第几页起+连着几页，一页 4 KB）。
要兼容 Python 3.9。小测试在 工具/CI先读的测试.py。
"""
import ctypes
import hashlib
import os
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

页 = 4096
哪些夹 = ('/usr/share/swift/usr', '/usr/lib/x86_64-linux-gnu', '/usr/lib/aarch64-linux-gnu', '/usr/lib/gcc', '/usr/bin')
隔得近 = 16      # 两段隔不到 64 KB 就当一段读：多读几页比多跑一趟硬盘快
一口 = 1 << 20   # 一回最多读 1 MB，几十路分着读
几路 = 32


def 在内存里的(路径, 大小):
    """[(从第几页起, 连着几页), …]"""
    库 = ctypes.CDLL(None, use_errno=True)
    库.mmap.restype = ctypes.c_void_p
    库.mmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_long]
    库.mincore.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p]
    库.munmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    几页 = (大小 + 页 - 1) // 页
    开着 = os.open(路径, os.O_RDONLY)
    try:
        地址 = 库.mmap(None, 大小, 1, 1, 开着, 0)  # 只读、共享；只看不读，不会把它读进来
        if 地址 in (None, ctypes.c_void_p(-1).value):
            return []
        格 = (ctypes.c_ubyte * 几页)()
        成 = 库.mincore(地址, 大小, 格) == 0
        库.munmap(地址, 大小)
    finally:
        os.close(开着)
    return 连起来([i for i, 有 in enumerate(格) if 有 & 1]) if 成 else []


def 连起来(哪几页):
    段们 = []
    for i in 哪几页:
        if 段们 and i - sum(段们[-1]) <= 隔得近:
            段们[-1] = (段们[-1][0], i - 段们[-1][0] + 1)
        else:
            段们.append((i, 1))
    return 段们


def 记(清单):
    行们, 共 = [], 0
    for 夹 in 哪些夹:
        for 根, _, 文件们 in os.walk(夹):
            for 名 in 文件们:
                路径 = os.path.join(根, 名)
                if os.path.islink(路径) or not os.path.isfile(路径) or os.path.getsize(路径) < 页:
                    continue
                大小 = os.path.getsize(路径)
                段们 = 在内存里的(路径, 大小)
                if 段们:
                    共 += sum(长 for _, 长 in 段们)
                    行们.append(f'{路径}\t{大小}\t' + ','.join(f'{起}+{长}' for 起, 长 in 段们))
    Path(清单).write_text('\n'.join(sorted(行们)) + '\n', encoding='utf-8')
    print(f'记下了：{len(行们)} 个文件，{共 * 页 >> 20} MB')
    return 0


def 哪一版(夹='/usr/share/swift/usr'):
    """编译工具换了版本，那几个大文件的大小一定跟着变。没装编译工具的回空。"""
    料 = ['%s %d' % (文件.relative_to(夹), 文件.stat().st_size)
         for 样 in ('bin/swift-*', 'lib/swift/linux/*.so') for 文件 in sorted(Path(夹).glob(样)) if 文件.is_file()]
    return hashlib.sha256('\n'.join(料).encode()).hexdigest()[:16] if 料 else ''


def 读清单(文字):
    """{路径: (多大, [(从第几页起, 连着几页), …])}"""
    表 = {}
    for 行 in 文字.splitlines():
        路径, 大小, 段们 = 行.split('\t')
        表[路径] = (int(大小), [tuple(map(int, 段.split('+'))) for 段 in 段们.split(',')])
    return 表


def 分口(段们):
    """[(从第几个字节起, 读多少), …]，一口不超过 1 MB。"""
    return [(起, min(一口, 到 - 起)) for 头, 长 in 段们 for 到 in [(头 + 长) * 页] for 起 in range(头 * 页, 到, 一口)]


def 读(清单):
    if not Path(清单).is_file():
        print('还没有清单')
        return 1
    表 = 读清单(Path(清单).read_text(encoding='utf-8'))
    对得上 = {路径: 段们 for 路径, (大小, 段们) in 表.items() if os.path.isfile(路径) and os.path.getsize(路径) == 大小}
    开着 = {路径: os.open(路径, os.O_RDONLY) for 路径 in 对得上}
    活 = [(开着[路径], 起, 多少) for 路径, 段们 in 对得上.items() for 起, 多少 in 分口(段们)]
    with ThreadPoolExecutor(几路) as 池:
        共 = sum(池.map(lambda 一: len(os.pread(一[0], 一[2], 一[1])), 活))
    print(f'先读了 {共 >> 20} MB；{len(表)} 个文件里 {len(表) - len(对得上)} 个对不上')
    return 0 if len(对得上) * 10 >= len(表) * 9 else 1


if __name__ == '__main__':
    if sys.argv[1:] == ['哪一版']:
        print(哪一版())
    elif len(sys.argv) == 3 and sys.argv[1] in ('记', '读'):
        sys.exit({'记': 记, '读': 读}[sys.argv[1]](sys.argv[2]))
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
