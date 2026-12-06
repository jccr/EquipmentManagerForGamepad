#!/bin/sh
# Offline tests for Equipment Manager for Gamepad.
#   ./run-all.sh [addon dir]    (default: ../src)
cd "$(dirname "$0")" || exit 1
ADDON=${1:-../src}
TOC=$(ls "$ADDON"/*.toc 2>/dev/null | head -1)
[ -d node_modules ] || npm install --silent || exit 1
echo "Testing: $ADDON"
fail=0
step() { # name, command...
  name=$1; shift
  out=$("$@" 2>&1); status=$?
  if [ $status -ne 0 ] || printf '%s\n' "$out" | grep -qE '^(FAIL|ERR)|Error:'; then
    echo "FAIL  $name"; printf '%s\n' "$out" | sed 's/^/      /'; fail=$((fail + 1))
  else
    echo "ok    $name"; [ -n "$VERBOSE" ] && printf '%s\n' "$out" | sed 's/^/      /'
  fi
}
step "parse (files + snippets)" node checks/parse.js "$ADDON"
# Every .lua file, embedded libraries in subfolders included.
# (Read line by line so paths with spaces work, e.g. the installed copy.)
find "$ADDON" -name '*.lua' | sort > .lua-files
while IFS= read -r f; do
  step "locals  ${f#"$ADDON"/}" node checks/locals.js "$f"
  step "globals ${f#"$ADDON"/}" node checks/globals.js "$f" "$TOC"
done < .lua-files
rm -f .lua-files
step "full load + scenarios" node fullload.js "$ADDON"
echo
[ $fail -eq 0 ] && echo "All passed." || echo "$fail failed."
exit $fail
