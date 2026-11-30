#!/usr/bin/env bash
# Checks the isolation between two tenant namespaces and their internet egress.
#
#   tests/check-tenancy.sh <namespace-a> <namespace-b>
#
# Starts a web server pod in namespace A, then asserts with short-lived client
# pods that:
#   - a pod in namespace A reaches the server;
#   - a pod in namespace B does not reach it;
#   - a pod in namespace A reaches the internet over HTTPS.
# Prints one PASS/FAIL line per assertion and exits non-zero on any failure.
# All pods are named tenancy-check-* and removed on exit.

set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <namespace-a> <namespace-b>" >&2
  exit 2
fi

ns_a=$1
ns_b=$2
server=tenancy-check-server
server_image=busybox:1.37
client_image=curlimages/curl:8.11.1
failures=0

cleanup() {
  for ns in "$ns_a" "$ns_b"; do
    kubectl get pods -n "$ns" -o name 2>/dev/null \
      | grep '^pod/tenancy-check-' \
      | xargs -r kubectl delete -n "$ns" --ignore-not-found --grace-period=1 >/dev/null || true
  done
}
trap cleanup EXIT

report() { # report <PASS|FAIL> <description>
  echo "$1: $2"
  [[ $1 == PASS ]] || failures=$((failures + 1))
}

# check <description> <expect: ok|blocked> <namespace> <url>
#
# The client waits before connecting: the k3s network policy controller adds a
# new pod's IP to the allowed sources a few seconds after the pod starts, and
# rejects its traffic until then. Without the wait, "blocked" would prove
# nothing.
check() {
  local description=$1 expect=$2 ns=$3 url=$4 result
  # $1 is expanded by the client pod's shell, not here: single quotes intended.
  # shellcheck disable=SC2016
  if kubectl run "tenancy-check-client-$RANDOM" -n "$ns" \
      --image="$client_image" --restart=Never --rm -i --quiet \
      --pod-running-timeout=2m --command -- \
      sh -c 'sleep 5; exec curl -s -o /dev/null --max-time 5 "$1"' _ "$url" \
      >/dev/null 2>&1; then
    result=ok
  else
    result=blocked
  fi
  if [[ $result == "$expect" ]]; then
    report PASS "$description"
  else
    report FAIL "$description (expected $expect, got $result)"
  fi
}

for ns in "$ns_a" "$ns_b"; do
  if ! kubectl get namespace "$ns" >/dev/null 2>&1; then
    report FAIL "namespace $ns exists"
  fi
done
if [[ $failures -gt 0 ]]; then
  exit 1
fi

kubectl run "$server" -n "$ns_a" --image="$server_image" --restart=Never \
  --command -- httpd -f -p 8080 >/dev/null
kubectl wait -n "$ns_a" --for=condition=Ready "pod/$server" --timeout=2m >/dev/null
server_ip=$(kubectl get pod "$server" -n "$ns_a" -o jsonpath='{.status.podIP}')

check "$ns_a reaches a pod in $ns_a" ok "$ns_a" "http://$server_ip:8080/"
check "$ns_b does not reach a pod in $ns_a" blocked "$ns_b" "http://$server_ip:8080/"
check "$ns_a reaches the internet over HTTPS" ok "$ns_a" "https://example.com"

[[ $failures -eq 0 ]]
