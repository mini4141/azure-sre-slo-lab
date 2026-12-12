#!/usr/bin/env bash
# Port-forwards to Grafana, Alertmanager and Prometheus on AKS, for the screenshot container (listens on all interfaces
# so it is reachable as host.docker.internal). Keeps its own pid file so it only stops what it started.
#   scripts/pf.sh start | stop
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export KUBECONFIG="$(winpath "$ROOT/.local/kubeconfig")"
PIDS=.local/pf.pids
stop() {
  if [ -f "$PIDS" ]; then while read -r pid; do kill "$pid" 2>/dev/null || true; done < "$PIDS"; rm -f "$PIDS"; fi
}
case "${1:?start or stop}" in
  start)
    stop
    for spec in grafana:3000:13000 alertmanager:9093:19093 prometheus:9090:19090; do
      IFS=: read -r svc port local_port <<<"$spec"
      kubectl -n payments port-forward --address 0.0.0.0 "svc/$svc" "$local_port:$port" >/dev/null 2>&1 &
      echo $! >> "$PIDS"
    done
    sleep 4 ;;
  stop) stop ;;
esac
