#!/usr/bin/env bash
# Runs a command (the dependency-resolution step of processor/Dockerfile) and,
# if it fails, runs it again with exponential backoff.
#
# Maven already retries HTTP 429 and 5xx itself (.mvn/maven.config). This outer
# retry covers what Maven does not: timeouts and connection errors, and a
# rate limit that outlasts Maven's own retries.
#
#   MVN_RETRY_ATTEMPTS   attempts in total (default 4)
#   MVN_RETRY_DELAY      first delay in seconds; it doubles after each failure (default 15)
#   MVN_RETRY_MAX_DELAY  cap on a single delay in seconds (default 120)
#
# With the defaults, the script waits at most 15 + 30 + 60 = 105 s between
# attempts. Each attempt can itself take up to Maven's own retry window
# (about 550 s at worst with .mvn/maven.config), so the worst case is about
# 4 x 550 + 105 s, roughly 40 minutes. The script exits with the command's
# exit code after the last attempt.
set -uo pipefail

attempts="${MVN_RETRY_ATTEMPTS:-4}"
delay="${MVN_RETRY_DELAY:-15}"
max_delay="${MVN_RETRY_MAX_DELAY:-120}"

if [ "$#" -eq 0 ]; then
  echo "usage: mvn-retry.sh <command> [args...]" >&2
  exit 2
fi

attempt=1
while true; do
  "$@"
  status=$?
  if [ "$status" -eq 0 ]; then
    exit 0
  fi
  if [ "$attempt" -ge "$attempts" ]; then
    echo "mvn-retry.sh: attempt ${attempt}/${attempts} failed (exit ${status}); giving up" >&2
    exit "$status"
  fi
  echo "mvn-retry.sh: attempt ${attempt}/${attempts} failed (exit ${status}); retrying in ${delay} s" >&2
  sleep "$delay"
  attempt=$((attempt + 1))
  delay=$((delay * 2))
  if [ "$delay" -gt "$max_delay" ]; then
    delay="$max_delay"
  fi
done
