#!/bin/sh
# 手元の Mac から iBook にファイルを送り、iBook 上で make を実行するスクリプト
#
# 使い方（手元の Mac で）:
#   tools/ibook.sh            … 送ってビルド（make）
#   tools/ibook.sh run        … 送ってビルドして起動（make run）
#   tools/ibook.sh runtest    … テスト用 10 万字ファイルを開いて起動
#   tools/ibook.sh clean      … iBook 側のビルド結果を消す

HOST=ibook
REMOTE_DIR=developer/LightWriter
cd "$(dirname "$0")/.." || exit 1

# build フォルダ・Mac の隠しファイル・git の記録（.git）は送らない。
# 手元と iBook で時計がずれているので、更新時刻はコピーしない（-t を付けない）。
# 中身で比べて（-c）変わったファイルだけ送ると、iBook 側の時刻で「新しい」と判断される。
rsync -rcz --delete --exclude build/ --exclude .DS_Store --exclude .git/ ./ "$HOST:$REMOTE_DIR/" 2>&1 \
    | grep -v -e 'post-quantum' -e 'store now' -e 'upgraded'

ssh "$HOST" "cd $REMOTE_DIR && make $*" 2>&1 \
    | grep -v -e 'post-quantum' -e 'store now' -e 'upgraded'
