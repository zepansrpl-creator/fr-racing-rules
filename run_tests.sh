#!/bin/sh
set -e
cd "$(dirname "$0")"
luajit tests/test_logic.lua
luajit tests/test_sim.lua
luacheck fr_racing_rules.lua
node tests/test_worker.mjs
