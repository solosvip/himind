"""安装事务：先核对签名，停旧版，备份，替换，启动；失败时放回旧应用。
资料库在哪照外框记的位置（第 1 段第 36 张：第一次打开 himind 时选的，记在 位置记录 里）；这台 Mac 上头一回装、还没选过的，
只打开窗口不登记后台，让窗口先问资料库放哪，选好了外框自己登记。"""
from __future__ import annotations

import argparse
import shutil
import subprocess
import tempfile
from pathlib import Path

from 升级前备份 import 备份
from 应用签名 import 正式编号, 检查编号, 验证
from 安装进程 import 启动, 停用, 打开窗口


def 检查位置(应用: Path, 资料库: Path, 端口: int):
    临时根们 = (Path('/tmp').resolve(), Path(tempfile.gettempdir()).resolve())
    应用, 资料库 = 应用.resolve(), 资料库.resolve()
    if not all(any(路径.is_relative_to(根) for 根 in 临时根们) for 路径 in (应用, 资料库)):
        raise ValueError('检查版的安装位置、资料库都必须在临时文件夹里')
    if not 1 <= 端口 <= 65535 or 端口 == 17861:
        raise ValueError('检查版要写独立的有效端口，不能用正式的 17861')
    if 资料库.is_relative_to(应用) or 应用.is_relative_to(资料库):
        raise ValueError('资料库和应用不能互相包含')


def 位置记录(家: Path) -> Path:
    """外框记资料库放哪的文件（和 app/Sources/Shared/LibraryLocation.swift 的 record 一样）"""
    return 家 / 'Library/Application Support/himind/资料库位置.txt'


def 记着的资料库(家: Path) -> Path:
    """照位置记录找资料库：一行路径，~/ 开头的从家目录算起；没记过、读不懂的是「文稿」里那个（后台也这样找）"""
    try:
        行 = 位置记录(家).read_text(encoding='utf-8').splitlines()[0].strip()
    except (OSError, UnicodeDecodeError, IndexError):
        行 = ''
    if 行.startswith('~/') and len(行) > 2:
        return 家 / 行[2:]
    if 行.startswith('/') and len(行) > 1:
        return Path(行)
    return 家 / 'Documents/himind资料库'


def 要先问放哪(检查端口: int | None, 有旧版: bool, 记录: Path | None) -> bool:
    """正式版、这台 Mac 上头一回装、也没选过资料库放哪：先不登记后台（登记了后台会直接在「文稿」里建资料库，窗口就不问了）"""
    return 检查端口 is None and not 有旧版 and 记录 is not None and not 记录.exists()


def 拷应用(来源, 去处):
    """照苹果自带的 ditto 拷：权限、链接、扩展属性原样。没有它的机器（GitHub 的 Linux，只跑小测试）照着链接拷一份。"""
    if Path('/usr/bin/ditto').exists():
        subprocess.run(['/usr/bin/ditto', str(来源), str(去处)], check=True)
    else:
        shutil.copytree(来源, 去处, symlinks=True)


def 安装(来源: Path, 目标: Path, 资料库: Path, 检查端口: int | None = None, 记录: Path | None = None) -> bool:
    来源, 目标, 资料库 = 来源.resolve(), 目标.resolve(), 资料库.resolve()
    编号 = 检查编号 if 检查端口 is not None else 正式编号
    if 检查端口 is not None:
        检查位置(目标, 资料库, 检查端口)
    elif 目标 != Path('/Applications/himind.app'):
        raise ValueError('正式版只安装到 /Applications/himind.app')
    if 来源 == 目标 or 来源.is_relative_to(目标) or 目标.is_relative_to(来源):
        raise ValueError('打包位置与安装位置必须分开')
    验证(来源, 编号)
    if 目标.exists():
        验证(目标, 编号, 齐全=False)  # 装着的旧版可能还没有后来才加的程序（比如 restic）
    目标.parent.mkdir(parents=True, exist_ok=True)
    锁 = 目标.parent / f'.{目标.name}.安装中'
    try:
        锁.mkdir()
    except FileExistsError:
        raise RuntimeError(f'已有安装在进行；若上次异常中断，请确认没有安装命令在跑后移走 {锁}') from None
    try:
        临时 = Path(tempfile.mkdtemp(prefix='.himind-install-', dir=目标.parent))
        保留恢复文件 = False
        try:
            新 = 临时 / 目标.name
            旧 = 临时 / 'old.app'
            拷应用(来源, 新)
            验证(新, 编号)
            有旧版 = 目标.exists()
            新已放入 = False
            阶段 = '停用旧版'
            try:
                if 有旧版:
                    停用(目标, 检查端口)
                阶段 = '备份资料库'
                快照 = 备份(资料库)
                if 快照:
                    print(f'升级前备份：{快照}', flush=True)
                阶段 = '替换应用'
                if 有旧版:
                    目标.rename(旧)
                新.rename(目标)
                新已放入 = True
                阶段 = '启动新版'
                先问放哪 = 要先问放哪(检查端口, 有旧版, 记录)
                if 先问放哪:
                    打开窗口(目标)
                    就绪 = False
                else:
                    就绪 = 启动(目标, 资料库, 检查端口)
            except BaseException as 安装错误:
                # 不回滚资料库：迁移只增不删。只放回应用；第一次安装失败则保留应用供排查。
                try:
                    if 新已放入:
                        停用(目标, 检查端口)
                    if 旧.exists():
                        if 目标.exists():
                            shutil.rmtree(目标)
                        旧.rename(目标)
                except BaseException as 恢复错误:
                    保留恢复文件 = True
                    raise RuntimeError(f'安装在「{阶段}」失败：{安装错误}；未能自动恢复，后台状态未确认，恢复文件保留在 {临时}，请用户处理') from 恢复错误
                if 有旧版:
                    try:
                        恢复就绪 = 启动(目标, 资料库, 检查端口)
                    except BaseException as 恢复错误:
                        raise RuntimeError(f'安装在「{阶段}」失败：{安装错误}；旧应用已恢复，但后台未能恢复：{恢复错误}') from 恢复错误
                    后台状态 = '后台已启动' if 恢复就绪 else '后台仍需在系统设置中允许'
                    print(f'安装在「{阶段}」失败：{安装错误}；旧应用已恢复，{后台状态}', flush=True)
                raise
        finally:
            if not 保留恢复文件:
                shutil.rmtree(临时)
        if 先问放哪:
            print('应用已安装，打开了 himind：先在窗口里定资料库放哪，点「开始使用」以后后台自己开起来', flush=True)
        else:
            print('安装完成，后台已启动' if 就绪 else '应用已安装；请在系统设置中允许 himind 在后台运行', flush=True)
        return 就绪
    finally:
        锁.rmdir()


def main():
    参数 = argparse.ArgumentParser(description=__doc__)
    参数.add_argument('来源', type=Path)
    参数.add_argument('--check-destination', type=Path)
    参数.add_argument('--check-port', type=int)
    参数.add_argument('--library', type=Path)
    选项 = 参数.parse_args()
    if 选项.check_destination is not None or 选项.check_port is not None:
        if 选项.check_destination is None or 选项.check_port is None or 选项.library is None:
            参数.error('检查版需要同时写 --check-destination、--check-port、--library')
        安装(选项.来源, 选项.check_destination, 选项.library, 选项.check_port)
        return
    记录 = 位置记录(Path.home())
    资料库 = 记着的资料库(Path.home())
    if 选项.library is not None and 选项.library.resolve() != 资料库.resolve():
        参数.error(f'正式后台用的资料库是 {资料库}（第一次打开 himind 时选的，记在 {记录}）；--library 只给临时检查用')
    # 真正退出窗口、暂停后台、换掉应用之前，在终端向用户本人确认。
    print(f'将退出旧的 himind 和后台，备份 {资料库}/数据库，换上 /Applications/himind.app，再在后台打开。')
    if input('同意安装请输入「安装」：').strip() != '安装':
        raise SystemExit('没有同意，未安装')
    安装(选项.来源, Path('/Applications/himind.app'), 资料库, 记录=记录)


if __name__ == '__main__':
    main()
