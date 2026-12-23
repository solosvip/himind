# 全链路检查挑端口号：跑检查.sh 拼进来（source），用它的 $work、$e2e_chain、$chain_order。
# 一台机器上几串同时跑，每一串只从自己那一段里挑（一段一百个），一串里挑过的不再给第二回。原来是让系统随便给一个、马上放开，
# 过一会儿才真的去占：中间被别的服务占走，请求就问到别人那里去了（2026-12-23「备份到服务器」把设置发给了图片服务，回 501）。
# 段从 21000 排起：避开系统给往外连的程序随手发的号（苹果 49152 起，Linux 32768 起）和正式 himind 的 17861、17862。
ports_from=$(( 21000 + 100 * ${chain_order[(Ie)$e2e_chain]} ))
free_port() {
  local one
  mkdir -p $work/挑过的端口
  for one in {$ports_from..$(( ports_from + 99 ))}; do
    # 建文件夹只有头一个建得成：同一串里前后台一起挑，也不会挑到同一个
    mkdir $work/挑过的端口/$one 2>/dev/null || continue
    python3 -c 'import socket, sys; socket.socket().bind(("127.0.0.1", int(sys.argv[1])))' $one 2>/dev/null || continue
    print -r -- $one
    return
  done
  print -ru2 -- "✗ $ports_from 起的一百个端口都有人占着"
  return 1
}
