#!/usr/bin/env bash
# 把服务端部署到测试服（用户级 systemd，不需要 sudo）：
#   交叉编译 → 上传新二进制和整套 configs 到暂存 → 停服（SIGTERM，在线角色先存档）
#   → 打包备份旧的二进制、configs、data → 换上新的 → 启动 → 健康检查。
# 存档 data/ 不会被覆盖。
#
#   server/deploy/deploy.sh
#
# 环境变量：DEPLOY_HOST（必填，目标服务器地址）、DEPLOY_PORT（默认 22）、DEPLOY_USER（必填，SSH 用户）、
# DEPLOY_DIR（远端 home 下的目录，mirserver）、DEPLOY_HEALTH（http://<host>:18080/healthz）。
set -euo pipefail

HOST=${DEPLOY_HOST:?请设置 DEPLOY_HOST（目标服务器地址）}
PORT=${DEPLOY_PORT:-22}
REMOTE_USER=${DEPLOY_USER:?请设置 DEPLOY_USER（SSH 用户）}
DIR=${DEPLOY_DIR:-mirserver}
HEALTH=${DEPLOY_HEALTH:-http://$HOST:18080/healthz}
TARGET="$REMOTE_USER@$HOST"

cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

echo "== build linux/amd64"
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -o "$work/mirserver" ./cmd/server

remote() { ssh -o BatchMode=yes -p "$PORT" "$TARGET" "$@"; }

echo "== upload to ~/$DIR (staging)"
remote "mkdir -p ~/$DIR ~/.config/systemd/user && rm -rf ~/$DIR/configs.new && mkdir ~/$DIR/configs.new"
tar -C configs -czf - . | remote "tar -xzf - -C ~/$DIR/configs.new"
scp -q -P "$PORT" "$work/mirserver" "$TARGET:$DIR/mirserver.new"
scp -q -P "$PORT" deploy/mirserver.service "$TARGET:.config/systemd/user/mirserver.service"

echo "== stop, back up, swap, start"
remote bash -s -- "$DIR" <<'EOF'
set -euo pipefail
dir=$HOME/$1
cd "$dir"
systemctl --user daemon-reload
systemctl --user stop mirserver.service || true
stamp=$(date +%Y%m%d-%H%M%S)
backup=$HOME/$(basename "$dir")-backup-$stamp.tgz
tar -czf "$backup" --ignore-failed-read mirserver configs data 2>/dev/null || true
echo "backup: $backup"
rm -rf configs && mv configs.new configs
mv mirserver.new mirserver && chmod 755 mirserver
systemctl --user enable --now mirserver.service
sleep 2
systemctl --user --no-pager --lines=12 status mirserver.service
EOF

echo "== health: $HEALTH"
for _ in $(seq 1 10); do
  if body=$(curl -fsS --max-time 3 "$HEALTH"); then
    echo "healthz: $body"
    exit 0
  fi
  sleep 1
done
echo "health check failed" >&2
exit 1
