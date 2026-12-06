# Equipment Manager for Gamepad

# The recipes are sh. Git for Windows ships one, but doesn't put it on the
# PATH that PowerShell sees, so point at it directly.
set windows-shell := ["C:/Program Files/Git/bin/sh.exe", "-cu"]

# The game's AddOns folder. Override with the WOW_ADDONS environment variable.
default_addons := if os() == "windows" {
    "C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns"
} else {
    "/Applications/World of Warcraft/_forever_/Interface/AddOns"
}
addons := env("WOW_ADDONS", default_addons)
dest := addons / "EquipmentManagerForGamepad"

# List the recipes
default:
    @just --list

# Run the offline test suite (default: src; or pass another addon folder)
test dir="src":
    cd test && ./run-all.sh "{{absolute_path(dir)}}"

# Test, then install src into the game's AddOns folder (then /reload in game)
build: test install

[private]
[unix]
install:
    @test -d "{{addons}}" || { echo "AddOns folder not found: {{addons}}"; exit 1; }
    rsync -a --delete --exclude .DS_Store src/ "{{dest}}/"
    @echo "Installed to {{dest}}"

# robocopy /MIR mirrors like rsync --delete. Exit codes below 8 mean success.
# MSYS_NO_PATHCONV stops Git Bash from rewriting /MIR into a path.
[private]
[windows]
install:
    @test -d "{{addons}}" || { echo "AddOns folder not found: {{addons}}"; exit 1; }
    @MSYS_NO_PATHCONV=1 robocopy src "{{dest}}" /MIR /XF .DS_Store /NJH /NJS /NDL /NP; \
        [ $? -lt 8 ] || { echo "robocopy failed"; exit 1; }
    @echo "Installed to {{dest}}"
