# aws-ssm -- completion + aliases for the Session Manager picker.
# Sourced from ~/.bashrc / ~/.zshrc. Unlike aws-switch this does NOT need to be
# a function: aws-ssm only runs a session, it never exports into your shell.

alias awssm='aws-ssm'
alias awsj='aws-ssm --jump'

# completion over the cached SSM inventory for the account you are in
_aws_ssm_candidates() {
  AWS_SSM_ACCOUNT="${AWS_SWITCH_ACCOUNT_ID:-}" \
  AWS_SSM_REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-}}" \
  python3 - <<'PY' 2>/dev/null
import glob, json, os
acct = os.environ.get("AWS_SSM_ACCOUNT") or "*"
region = os.environ.get("AWS_SSM_REGION") or "*"
pat = os.path.expanduser(f"~/.aws/aws-ssm/instances-{acct}-{region}.json")
files = glob.glob(pat) or glob.glob(os.path.expanduser("~/.aws/aws-ssm/instances-*.json"))
names = set()
for f in files:
    try:
        for i in json.load(open(f)).get("instances", []):
            for key in ("name", "id"):
                if i.get(key):
                    names.add(i[key])
    except Exception:
        pass
print(" ".join(sorted(n for n in names if " " not in n)))
PY
}

_AWS_SSM_OPTS="--profile --region --list --refresh --jump --tag --offline --port --tunnel
--local-port --ssh --document --parameters --reason --plain --install-plugin -l -r -j -p -t -L"

if [ -n "$BASH_VERSION" ]; then
  _aws_ssm_complete() {
    local cur="${COMP_WORDS[COMP_CWORD]}"
    if [[ "$cur" == -* ]]; then
      COMPREPLY=($(compgen -W "$_AWS_SSM_OPTS" -- "$cur"))
    else
      COMPREPLY=($(compgen -W "$(_aws_ssm_candidates)" -- "$cur"))
    fi
  }
  complete -F _aws_ssm_complete aws-ssm awssm

elif [ -n "$ZSH_VERSION" ]; then
  if ! whence compdef >/dev/null 2>&1; then
    autoload -Uz compinit && compinit -C
  fi
  _aws_ssm_complete() {
    local -a cands
    if [[ ${words[CURRENT]} == -* ]]; then
      cands=(${=_AWS_SSM_OPTS})
    else
      cands=(${=$(_aws_ssm_candidates)})
    fi
    compadd -a cands
  }
  if whence compdef >/dev/null 2>&1; then
    compdef _aws_ssm_complete aws-ssm awssm
  fi
fi
