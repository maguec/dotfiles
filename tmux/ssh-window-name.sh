#!/usr/bin/env bash
# Extract the target hostname from a running ssh command on the given pane tty
# and print "SSH-<hostname>" for tmux window titles.

set -euo pipefail

tty="${1:-}"
tty="${tty#/dev/}"

if [[ -z "$tty" ]]; then
  echo "SSH"
  exit 0
fi

# Prefer the foreground ssh process (+ in stat), fall back to any ssh on the tty.
pid=""
fallback_pid=""
while read -r stat p comm; do
  if [[ "$comm" == "ssh" ]]; then
    if [[ "$stat" == *+* ]]; then
      pid="$p"
      break
    fi
    [[ -z "$fallback_pid" ]] && fallback_pid="$p"
  fi
done < <(ps -t "$tty" -o stat=,pid=,comm= 2>/dev/null || true)

pid="${pid:-$fallback_pid}"
if [[ -z "$pid" || ! -r "/proc/$pid/cmdline" ]]; then
  echo "SSH"
  exit 0
fi

mapfile -d '' -t args < "/proc/$pid/cmdline"

# OpenSSH single-letter flags that take an argument (see man ssh).
arg_flags="BbcDEeFIiJLlmOoPpQRSWw"

host=""
i=1
while (( i < ${#args[@]} )); do
  arg="${args[$i]}"
  if [[ "$arg" == "--" ]]; then
    (( i += 1 ))
    if (( i < ${#args[@]} )); then
      host="${args[$i]}"
    fi
    break
  elif [[ "$arg" == -* && "$arg" != "-" ]]; then
    flags="${arg#-}"
    j=0
    while (( j < ${#flags} )); do
      ch="${flags:$j:1}"
      if [[ "$arg_flags" == *"$ch"* ]]; then
        # If there are remaining chars in this token, they are the option value.
        # Otherwise, the next argv element is the option value.
        if (( j + 1 == ${#flags} )); then
          (( i += 1 ))
        fi
        break
      fi
      (( j += 1 ))
    done
  else
    host="$arg"
    break
  fi
  (( i += 1 ))
done

if [[ -z "$host" ]]; then
  echo "SSH"
  exit 0
fi

# Strip ssh:// URI prefix, user@, and :port if present.
if [[ "$host" == ssh://* ]]; then
  host="${host#ssh://}"
  host="${host%%/*}"
  host="${host##*@}"
  host="${host%%:*}"
else
  host="${host##*@}"
fi

echo "SSH-${host}"
