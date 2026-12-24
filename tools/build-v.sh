#!/usr/bin/env bash
# Builds the V that gallery-dl is built with, in DIR (vendor/v by default): a commit of
# github.com/vlang/v, bootstrapped by the commit of github.com/vlang/vc generated from it.
set -euo pipefail
v_commit=732691ad59be03097649fb7a51339b3002931119
vc_commit=d0261b688ac09f1c0782c66c2060bdec1b54de68
dir=${1:-vendor/v}
git init -q "$dir"
git -C "$dir" fetch -q --depth 1 https://github.com/vlang/v "$v_commit"
git -C "$dir" checkout -q FETCH_HEAD
git init -q "$dir/vc"
git -C "$dir/vc" fetch -q --depth 1 https://github.com/vlang/vc "$vc_commit"
git -C "$dir/vc" checkout -q FETCH_HEAD
cd "$dir"
if [ "${OS:-}" = Windows_NT ]; then
	# Without --local it would build another commit of vc.
	cmd //c 'makev.bat -gcc --local'
	./v.exe -version
	exit
fi
# As V's GNUmakefile does, with the vc commit pinned.
sh ./cmd/tools/vc_compat.sh ./vc/v.c cc -DCUSTOM_DEFINE_v1_fallback -std=c99 -w -o v1 -- -lm -lpthread
./v1 -no-parallel -o v2 -gc none cmd/v
./v2 -nocache -o v -gc none cmd/v
rm -f v1 v2
# TCC, which compiles debug builds, and the garbage collector.
make latest_tcc
./v -version
