#!/usr/bin/env bash
# Installs kube-prometheus-stack + OpenTelemetry Collector into the cluster.
set -euo pipefail

NAMESPACE="${NAMESPACE:-monitoring}"
KPS_RELEASE="${KPS_RELEASE:-monitoring}"
OTEL_RELEASE="${OTEL_RELEASE:-otel-collector}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MONITORING_DIR="$(cd "$SCRIPT_DIR/../monitoring" && pwd)"

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add open-telemetry https://open-telemetry.github.io/opentelemetry-helm-charts >/dev/null
helm repo update >/dev/null

kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install "$KPS_RELEASE" prometheus-community/kube-prometheus-stack \
  -n "$NAMESPACE" \
  -f "$MONITORING_DIR/prometheus/values.yaml" \
  --wait

helm upgrade --install "$OTEL_RELEASE" open-telemetry/opentelemetry-collector \
  -n "$NAMESPACE" \
  -f "$MONITORING_DIR/otel-collector/values.yaml" \
  --wait

# Auto-import any dashboard JSONs from monitoring/grafana/dashboards/.
if compgen -G "$MONITORING_DIR/grafana/dashboards/*.json" > /dev/null; then
  kubectl create configmap grafana-custom-dashboards \
    -n "$NAMESPACE" \
    --from-file="$MONITORING_DIR/grafana/dashboards/" \
    --dry-run=client -o yaml | kubectl apply -f -
  kubectl label configmap grafana-custom-dashboards \
    -n "$NAMESPACE" grafana_dashboard=1 --overwrite
fi

echo "Done."
