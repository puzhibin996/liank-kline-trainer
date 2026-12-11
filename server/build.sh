#!/bin/sh
set -eu

mkdir -p dist
cp server.js run.sh dist/
cp -R public dist/public
chmod 755 dist/run.sh

# 运行产物只依赖 Node 20 内置模块，无需安装第三方包
