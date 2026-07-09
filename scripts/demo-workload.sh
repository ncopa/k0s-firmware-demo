#!/bin/sh

set -eu

PROG=${0##*/}
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

DEMO_DIR=${DEMO_DIR:-$ROOT/.demo}
KUBECONFIG=${KUBECONFIG:-$DEMO_DIR/kubeconfig}
IMAGE=${DEMO_WORKLOAD_IMAGE:-nginx:alpine}
APP=${DEMO_WORKLOAD_NAME:-demo-workload}
CLIENT=${APP}-client

if [ -t 1 ]; then
	cmd_color=$(printf '\033[96m')
	reset=$(printf '\033[0m')
else
	cmd_color=
	reset=
fi

die() {
	printf '%s: %s\n' "$PROG" "$*" >&2
	exit 1
}

run() {
	printf '\n%s$ %s%s\n' "$cmd_color" "$*" "$reset"
	"$@"
}

need() {
	command -v "$1" >/dev/null 2>&1 || die "$1 is required"
}

need kubectl
[ -f "$KUBECONFIG" ] || die "kubeconfig not found: $KUBECONFIG; run 'make demo-up' before the talk"

export KUBECONFIG

kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $APP
  labels:
    app.kubernetes.io/name: $APP
spec:
  replicas: 1
  selector:
    matchLabels:
      app.kubernetes.io/name: $APP
  template:
    metadata:
      labels:
        app.kubernetes.io/name: $APP
    spec:
      containers:
        - name: nginx
          image: $IMAGE
          ports:
            - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: $APP
spec:
  selector:
    app.kubernetes.io/name: $APP
  ports:
    - name: http
      port: 80
      targetPort: 80
EOF

run kubectl rollout status "deployment/$APP" --timeout=120s
run kubectl get pods -o wide -l "app.kubernetes.io/name=$APP"
run kubectl get service "$APP"

kubectl delete job "$CLIENT" --ignore-not-found >/dev/null
run kubectl create job "$CLIENT" --image="$IMAGE" -- wget -qO- "http://$APP"
run kubectl wait --for=condition=complete "job/$CLIENT" --timeout=120s
run kubectl logs "job/$CLIENT"
kubectl delete job "$CLIENT" --ignore-not-found >/dev/null
