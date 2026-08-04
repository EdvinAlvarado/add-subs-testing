#!/usr/bin/env sh
set -eu

# Run the CLI through SBCL and forward all user arguments.
exec sbcl --script run.lisp "$@"
