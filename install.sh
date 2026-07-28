#!/usr/bin/env bash
# Install aws-ssm: the python core into ~/.local/bin, the aliases/completion into
# ~/.aws-ssm.sh, and a source line into ~/.bashrc / ~/.zshrc.
#
#   ./install.sh          copy the files (re-run after a git pull)
#   ./install.sh --link   symlink to this checkout instead (updates follow git)
#
# Idempotent: safe to run as many times as you like.
#
# aws-ssm imports the aws-switch core at runtime for its picker and SSO handling,
# so aws-switch has to be installed too: github.com/yotamkrief-nice/aws-switch

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORE_DST="$HOME/.local/bin/aws-ssm"
FUNC_DST="$HOME/.aws-ssm.sh"
SWITCH_CORE="$HOME/.local/bin/aws-switch"
LINK=0

for arg in "$@"; do
  case "$arg" in
    --link) LINK=1 ;;
    -h|--help) sed -n '2,12p' "${BASH_SOURCE[0]}" | cut -c3- ; exit 0 ;;
    *) echo "install.sh: unknown option $arg" >&2 ; exit 2 ;;
  esac
done

# ------------------------------------------------------------------ prereqs

command -v python3 >/dev/null || { echo "install.sh: python3 is required" >&2; exit 1; }
if ! command -v aws >/dev/null; then
  echo "install.sh: warning -- the AWS CLI v2 is not on PATH; aws-ssm needs it" >&2
fi

# ------------------------------------------------------------------ files

mkdir -p "$HOME/.local/bin"

if [ "$LINK" = 1 ]; then
  ln -sfn "$REPO/aws-ssm" "$CORE_DST"
  ln -sfn "$REPO/aws-ssm.sh" "$FUNC_DST"
  echo "linked  $CORE_DST -> $REPO/aws-ssm"
  echo "linked  $FUNC_DST -> $REPO/aws-ssm.sh"
else
  install -m 755 "$REPO/aws-ssm" "$CORE_DST"
  install -m 644 "$REPO/aws-ssm.sh" "$FUNC_DST"
  echo "installed  $CORE_DST"
  echo "installed  $FUNC_DST"
fi

# ------------------------------------------------------------------ rc files

# aws-ssm itself is a plain command on PATH -- unlike aws-switch it exports
# nothing into your shell. Only the aliases and completion need sourcing.
SNIPPET_MARK='# aws-ssm: Session Manager jump-server picker'
SNIPPET="$SNIPPET_MARK
[ -f \"\$HOME/.aws-ssm.sh\" ] && . \"\$HOME/.aws-ssm.sh\""

for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
  [ -e "$rc" ] || continue
  if grep -qF "$SNIPPET_MARK" "$rc"; then
    echo "already wired  $rc"
  else
    printf '\n%s\n' "$SNIPPET" >>"$rc"
    echo "wired          $rc"
  fi
done

# ------------------------------------------------------------------ sanity

if ! python3 -c "import ast,sys; ast.parse(open('$CORE_DST').read())" 2>/dev/null; then
  echo "install.sh: the installed core does not parse -- aborting" >&2
  exit 1
fi

echo
echo "Done. Run: aws-switch  (pick an account), then: aws-ssm"

if [ ! -f "$SWITCH_CORE" ]; then
  echo
  echo "Missing dependency: $SWITCH_CORE"
  echo "  aws-ssm reuses the aws-switch picker and SSO plumbing, so install it:"
  echo "    git clone git@github.com:yotamkrief-nice/aws-switch.git"
  echo "    cd aws-switch && ./install.sh"
fi

if ! command -v session-manager-plugin >/dev/null; then
  echo
  echo "Missing dependency: session-manager-plugin (the AWS CLI shells out to it"
  echo "  for every session). Install it with:  aws-ssm --install-plugin"
fi
