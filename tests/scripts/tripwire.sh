#!/bin/sh
# Stands in for a live-desktop command inside tests/scripts/isolated.sh.
# Reports through descriptor 7, which the parent opened outside the sandbox.
# (Not 9: display-tx.sh takes 9 for its lock and closes it for children, which
# would silence a report; /bin/sh may be dash, which needs a single digit.)
echo "${0##*/} $*" >&7 2>/dev/null
exit 1
