#!/bin/sh
# Run the planit.vim test suite headless: ./test/run.sh [vim binary]
cd "$(dirname "$0")/.." || exit 1
VIM="${1:-vim}"
"$VIM" -Nu NONE -i NONE -Es -S test/runner.vim </dev/null
