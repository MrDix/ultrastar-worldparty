#!/bin/sh
# Used by the tasks for the editors in dists/atom and dists/vscode.
#
#   compile.sh <folder of the project> <command>
#
# Commands: compile, compile-debug, compile-execute, compile-debug-execute,
# execute, execute-debug (start the game without compiling), compile-so (webcam
# library)
set -e
cd "$1"
name=WorldParty
case $2 in
  *debug*) name=WorldPartyDebug ;;
esac
case $2 in
  compile*)
    [ -f Makefile ] || { ./autogen.sh && ./configure; }
    ;;
esac
case $2 in
  compile-so) make all-deps ;;
  compile-debug*) make debug USDXWP_BIN_NAME=$name ;;
  compile*) make USDXWP_BIN_NAME=$name ;;
esac
case $2 in
  *execute*) game/$name -Benchmark ;;
esac
