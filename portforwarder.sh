#!/usr/bin/env bash
# Forward ciq service ports so other machines on the network can reach them.
# Usage:  ./forward-ciq.sh          start forwarding
#         ./forward-ciq.sh stop     stop all forwards started by this script

NS=ciq
PORTS=(4226 4227 4228 4229 7500)
LOGDIR=/tmp/ciq-port-forward

if [ "$1" = "stop" ]; then
  pkill -f "ciq-pf-loop" && echo "Stopped." || echo "Nothing running."
  pkill -f "kubectl port-forward -n $NS" 2>/dev/null
  exit 0
fi

mkdir -p "$LOGDIR"

# List "service-name port port ..." for every service in the namespace
SVC_PORTS=$(kubectl get svc -n "$NS" \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{range .spec.ports[*]}{.port}{" "}{end}{"\n"}{end}')

for p in "${PORTS[@]}"; do
  svc=$(echo "$SVC_PORTS" | awk -v p="$p" '{for(i=2;i<=NF;i++) if($i==p){print $1; exit}}')
  if [ -z "$svc" ]; then
    echo "WARNING: no service in namespace $NS exposes port $p - skipped"
    continue
  fi
  echo "Forwarding 0.0.0.0:$p -> svc/$svc:$p   (log: $LOGDIR/$p.log)"
  # Loop so the forward reconnects if the pod restarts
  nohup bash -c "exec -a ciq-pf-loop bash -c 'while true; do
      kubectl port-forward -n $NS svc/$svc $p:$p --address 0.0.0.0
      sleep 2
    done'" > "$LOGDIR/$p.log" 2>&1 &
done

echo
echo "From another machine, browse to http://$(hostname -I | awk '{print $1}'):<port>"
