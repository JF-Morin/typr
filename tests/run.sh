#!/usr/bin/env sh
# Runs every typr test headless. Needs nvim; the end-to-end test also needs nvzone/volt:
# set VOLT_PATH, otherwise lazy.nvim's install dir is used and the test is skipped if missing.
set -u
cd "$(dirname "$0")/.." || exit 1

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failed=0

run() {
  name=$1
  shift
  mkdir -p "$tmp/$name"
  if out=$(nvim --headless -u NONE --cmd "set rtp+=." -l "tests/$name.lua" "$@" 2>&1); then
    echo "ok    $name"
  else
    echo "FAIL  $name"
    echo "$out" | grep -v '^PASS' | sed 's/^/      /'
    failed=1
  fi
}

run stats "$tmp/stats"
run curriculum
run textgen
run progress "$tmp/progress"

volt=${VOLT_PATH:-$(nvim --headless -u NONE --cmd 'lua io.write(vim.fn.stdpath("data") .. "/lazy/volt")' +q 2>&1)}
if [ -d "$volt" ]; then
  VOLT_PATH=$volt run e2e "$tmp/e2e"
else
  echo "skip  e2e (volt not found, set VOLT_PATH)"
fi

exit $failed
