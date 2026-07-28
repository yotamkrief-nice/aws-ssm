# aws-ssm

Interactive AWS **Session Manager** picker. Companion to
[aws-switch](https://github.com/yotamkrief-nice/aws-switch): that one puts your shell in
an account, this one gets you onto a box inside it.

No public IP, no key pair, no VPN, no bastion stanza in `~/.ssh/config` — the session runs
over the SSM agent and lands in CloudTrail.

```
$ aws-switch dev-illum
✓ rnd-illuminate-dev-na1  (296329182579)

$ aws-ssm
  SSM targets · rnd-illuminate-dev-na1 · us-west-2
  38/38   ↑↓ move  ⏎ select  esc cancel  type to filter
  ❯
  ● dev-illum-jump-server       i-00e5aed6226573739  10.10.1.194   t3.micro   us-west-2a  [jump]
  ● dev-illum-jenkins-ci-slave  i-0eaf2b6166ef8e9fb  10.10.12.67   m5.xlarge  us-west-2a
  ● k6-env-dev/K6Client-dev     i-0f4b0336389edb484  10.10.12.175  m6g.2xlarge us-west-2a

✓ dev-illum-jump-server  (i-00e5aed6226573739)
  account : rnd-illuminate-dev-na1
  region  : us-west-2
  address : 10.10.1.194
  instance: t3.micro us-west-2a
  platform: Amazon Linux

  starting a shell — type exit to leave

sh-5.2$
```

## Why

- You don't have to know the instance id. It lists what SSM can actually reach and lets
  you fuzzy-pick, with the Name tag, private IP, type and AZ all on the row.
- It never asks which account you're in — it takes `AWS_PROFILE` / `AWS_REGION` from the
  shell `aws-switch` set up, so "switch account, hop on a box" is two words.
- Anything that looks like a jump box (`jump`, `bastion`, `jmp…`, in the name **or** any
  tag) is marked `[jump]` and sorted first, because that's usually the one you want.
  `aws-ssm -j` skips straight to it.
- Port-forwarding without remembering which of the two AWS documents to name, or which
  parameter shape they take.

## Install

```bash
git clone git@github.com:yotamkrief-nice/aws-ssm.git
cd aws-ssm
./install.sh          # or ./install.sh --link to symlink this checkout
exec $SHELL -l        # or: . ~/.aws-ssm.sh   (only needed for the aliases/completion)
```

Requirements:

| | |
| --- | --- |
| **python3** | stdlib only, no pip installs |
| **AWS CLI v2** | every call goes through it |
| **aws-switch** | [installed](https://github.com/yotamkrief-nice/aws-switch) — its core is imported at runtime for the picker and SSO handling |
| **session-manager-plugin** | `aws-ssm --install-plugin` will fetch and install it (it asks first) |

`aws-ssm` looks for the aws-switch core at `~/.local/bin/aws-switch`, then next to
itself, then in a sibling `../aws-switch/` checkout. `AWS_SWITCH_CORE=/path/to/aws-switch`
overrides all of that.

On the AWS side you need `ssm:StartSession` on the target, `ssm:DescribeInstanceInformation`
to list, and ideally `ec2:DescribeInstances` for the Name tags (without it you still get a
usable list, just hostnames instead of tags). Instances need the SSM agent running under an
instance profile that allows it — usually `AmazonSSMManagedInstanceCore`.

## Usage

```bash
aws-ssm                       # picker over every reachable target
aws-ssm jump                  # unambiguous query -> connect immediately
aws-ssm i-00e5aed6226573739   # or by id
aws-ssm -j                    # only jump/bastion hosts (one match -> straight in)
aws-ssm -                     # reconnect to the last target in this account+region
aws-ssm -l | grep jenkins     # list to stdout

# tunnel something *behind* the jump server onto your laptop
aws-ssm jump -t illum-dev.cluster-abc.us-west-2.rds.amazonaws.com:5432
psql -h localhost -p 5432 …

# tunnel a port on the instance itself
aws-ssm jump -p 8500 -L 18500

# real ssh over the SSM channel: scp, rsync, -A, -L, all of it
aws-ssm jump --ssh
aws-ssm jump --ssh ubuntu -- -A -o StrictHostKeyChecking=no

awssm / awsj                  # aliases for aws-ssm / aws-ssm --jump
```

An unambiguous query skips the picker. An ambiguous one opens the picker pre-filtered.
A query that literally appears in one name wins over the looser fuzzy matches, so `jump`
lands on `dev-illum-jump-server` and not also on `dev-illum-*j*enkins-ci-sla*v*e`.

| flag | what it does |
| --- | --- |
| `-l`, `--list` | print targets to **stdout** and exit |
| `-r`, `--refresh` | refetch the instance list (it's cached 10 min) |
| `-j`, `--jump` | only jump/bastion-looking hosts |
| `--tag K=V` | filter by tag, repeatable; bare `--tag K` just requires the key |
| `--offline` | also show instances whose agent isn't reporting |
| `-p`, `--port N` | forward port `N` **on the instance** to localhost |
| `-t`, `--tunnel HOST:PORT` | forward `HOST:PORT` reached **through** the instance |
| `-L`, `--local-port N` | pick the local end (default: same number, else a free port) |
| `--ssh [USER]` | ssh over SSM; user guessed from the platform if omitted |
| `--reason TEXT` | recorded on the session for auditing |
| `--document NAME` | run some other SSM session document |
| `--parameters JSON` | parameters for `--document` |
| `--profile P` / `--region R` | look somewhere other than the current shell's account |
| `--dry-run` | print the `aws ssm start-session` it would run, and stop |
| `--plain` | numbered prompt instead of the full-screen picker |
| `--install-plugin` | download + install `session-manager-plugin` (asks first) |

`-p` and `-t` differ in *where the far end is*: `-p 22` reaches port 22 **on the jump
server**; `-t db.internal:5432` reaches another host **from** the jump server. The second
is how you get to a private RDS. Both print exactly what to point your client at.

Tab completion over the cached instance names and ids works in bash and zsh.

### Picker keys

`↑`/`↓` or `^P`/`^N` move · `⏎` select · `esc`/`^C` cancel · `PgUp`/`PgDn`/`Home`/`End`
· type to filter · `⌫` delete · `^W` delete word · `^U` clear filter

## How it works

| file | role |
| --- | --- |
| `aws-ssm` | the python core — listing, picker, session/tunnel/ssh launching |
| `aws-ssm.sh` | aliases + completion (a plain command, so no shell function needed) |
| `install.sh` | puts both in place and wires your rc files |

**Listing.** `ssm describe-instance-information` says what's reachable; `ec2
describe-instances` fills in the Name tag, instance type, AZ and private IP. If your role
lacks `ec2:DescribeInstances` it says so once and falls back to SSM hostnames rather than
failing. Results are cached per account+region for 10 minutes (instances churn; `-r`
refetches).

**Which account.** Whatever the shell says: `--profile`, else `AWS_PROFILE`, else
`default`; region from `--region`, `AWS_REGION`, `AWS_DEFAULT_REGION`, then the profile's
own `region`. The account id comes from the profile's `sso_account_id` when it has one, so
the common path costs no `sts` call — and a stale `AWS_SWITCH_ACCOUNT_NAME` left over from
a hand-edited `AWS_PROFILE` can't mislabel anything.

**Tokens.** If the SSO token expired underneath you, aws-switch's silent refresh runs
(OIDC `CreateToken` against the cached registration, no browser) and the call is retried
once. Only if that fails do you get a login prompt.

**Connecting** is `exec`'d, not spawned: `aws ssm start-session` (or `ssh`) replaces the
process, so ctrl-c, window resizes and exit codes are all its own. `--ssh` builds the
`ProxyCommand` inline — nothing is written to your ssh config.

### Files it touches

| path | |
| --- | --- |
| `~/.local/bin/aws-ssm` | the core (installed) |
| `~/.aws-ssm.sh` | aliases + completion (installed, sourced from your rc) |
| `~/.aws/aws-ssm/instances-<account>-<region>.json` | target cache, 10 min TTL |
| `~/.aws/aws-ssm/last.json` | previous target per account+region, for `aws-ssm -` |

It never writes to `~/.aws/config` — that's aws-switch's job.

## Troubleshooting

**`cannot find the aws-switch core`** — install
[aws-switch](https://github.com/yotamkrief-nice/aws-switch), or point `AWS_SWITCH_CORE` at
its `aws-switch` file.

**`session-manager-plugin is not installed`** — `aws-ssm --install-plugin`, or follow the
AWS docs link it prints. The CLI shells out to that binary for every session.

**A box you know exists isn't listed** — its agent isn't reporting (`--offline` shows it as
`ConnectionLost`/`Inactive`), or it has no instance profile granting SSM, or you're in the
wrong region (`--region …`). Stale cache is the easy case: `-r`.

**`TargetNotConnected`** — the agent went away since the list was cached. `aws-ssm -r`.

**It's pointing at the wrong account** — it trusts the current shell. `awswho` to see where
you are, `aws-switch` to move.

**`AccessDeniedException … DescribeInstanceInformation`** — usually a region your
permission set doesn't allow, not a missing SSM policy. Check the region first.

**Picker looks garbled** — `--plain`, or `AWS_SWITCH_PLAIN=1` (shared with aws-switch).
`NO_COLOR=1` disables color only.

## Uninstall

```bash
rm -f ~/.local/bin/aws-ssm ~/.aws-ssm.sh
rm -rf ~/.aws/aws-ssm
# then delete the two 'aws-ssm: Session Manager jump-server picker' lines
# from ~/.bashrc and ~/.zshrc
```
