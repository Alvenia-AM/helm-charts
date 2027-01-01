#!/usr/bin/env bash
# SPDX-License-Identifier: EUPL-1.2
# Installs the alvenia chart on a throwaway kind cluster, uses it, then upgrades it from the previous release. The
# database runs beside the cluster, as in production. Needs docker, kind, kubectl, helm, curl and openssl.
set -euo pipefail

cd "$(dirname "$0")/.."
readonly CLUSTER=alvenia-chart-test
readonly POSTGRES=postgres:17@sha256:97fb53376be3e4fb1a8a61421daa69dcc3bf2fa39bda3259f5245f9a455af1a9
readonly CHART=charts/alvenia
readonly GATEWAY_API=https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.7.1/standard-install.yaml
readonly LOCAL=127.0.0.1:18081
work=$(mktemp -d)
export KUBECONFIG=$work/kubeconfig
password=$(openssl rand -hex 16)

cleanup() {
	local status=$?
	if [[ "$status" -ne 0 ]]; then
		kubectl get pods,jobs,events -A || true
		for namespace in volume shared; do
			kubectl -n "$namespace" logs -l app.kubernetes.io/name=alvenia --prefix --tail=20 || true
		done
	fi
	kind delete cluster --name "$CLUSTER" || true
	docker rm -f "$CLUSTER-postgres" >/dev/null || true
	rm -rf "$work"
	exit "$status"
}
trap cleanup EXIT

# Calls Alvenia as the administrator of the release in a namespace: request <namespace> <path> [curl options]
request() {
	local namespace=$1 path=$2 forward status=0
	shift 2
	kubectl -n "$namespace" port-forward svc/alvenia "${LOCAL#*:}:80" >/dev/null &
	forward=$!
	curl -sS --fail-with-body --retry 10 --retry-connrefused --retry-delay 1 -u "admin:$password" "$@" "http://$LOCAL$path" || status=$?
	# Already gone, it never served the port: what answered is not Alvenia.
	kill "$forward" || status=1
	wait "$forward" 2>/dev/null || true
	return "$status"
}

# Creates a namespace with its database and its sealing keys: prepare <namespace>
prepare() {
	docker exec "$CLUSTER-postgres" createdb -U postgres "$1"
	kubectl create namespace "$1"
	kubectl -n "$1" create secret generic alvenia-keys --from-literal=kek-1="$(openssl rand -base64 32)" --from-literal=index-1="$(openssl rand -base64 32)"
}

# Installs a chart: install <namespace> <chart> [helm options]
install() {
	local namespace=$1 chart=$2
	shift 2
	helm install alvenia "$chart" -n "$namespace" --set keys.existingSecret=alvenia-keys "$@" --wait --timeout 3m
}

kind create cluster --name "$CLUSTER" --wait 120s
kubectl apply --server-side -f "$GATEWAY_API" >/dev/null
docker run -d --name "$CLUSTER-postgres" --network kind -e POSTGRES_PASSWORD="$password" "$POSTGRES" >/dev/null
for _ in $(seq 30); do
	if docker exec "$CLUSTER-postgres" pg_isready -q -h 127.0.0.1 -U postgres; then
		break
	fi
	sleep 1
done
docker exec "$CLUSTER-postgres" pg_isready -h 127.0.0.1 -U postgres
server="postgres://postgres:$password@$(docker inspect -f '{{.NetworkSettings.Networks.kind.IPAddress}}' "$CLUSTER-postgres"):5432"

# The chart of the last release, or this one when none exists yet: its hooks then run a second time.
previous=$CHART
tag=$(git -c versionsort.suffix=-rc for-each-ref --count=1 --sort=-version:refname --format='%(refname:short)' 'refs/tags/alvenia-*')
if [[ -n "$tag" ]]; then
	git archive "$tag" "$CHART" | tar x -C "$work"
	previous=$work/$CHART
fi
echo "Upgrading from ${tag:-the chart itself}"

echo "== A volume on one node, the connection string in the values"
prepare volume
install volume "$previous" --set database.url="$server/volume?sslmode=disable" --set persistence.size=1Gi
echo "$password" | kubectl -n volume exec -i deploy/alvenia-serve -- /alvenia create-admin admin
request volume /api/v1beta/organizations/default/blob-stores --json '{"name":"default","type":"file","config":{"path":"blobs"}}'
request volume /api/v1beta/organizations/default/repositories --json '{"name":"files","format":"raw","type":"hosted","blob_store":"default"}'
echo "kept across the upgrade" > "$work/file"
request volume /repository/default/files/file -T "$work/file"
helm upgrade alvenia "$CHART" -n volume --reset-then-reuse-values --wait --timeout 5m
request volume /healthz
request volume /repository/default/files/file -o "$work/received"
cmp "$work/file" "$work/received"

echo "== Two instances without a volume, the connection string and the administrator in Secrets of their own"
prepare shared
kubectl -n shared create secret generic database --from-literal=uri="$server/shared?sslmode=disable"
kubectl -n shared create secret generic admin --from-literal=password="$password"
install shared "$previous" --set database.existingSecret=database --set database.existingSecretKey=uri --set admin.existingSecret=admin --set persistence.enabled=false --set serve.replicaCount=2
request shared /api/v1beta/organizations/default/repositories
# No controller runs here: the API server checks the route and the listeners against the Gateway API.
helm upgrade alvenia "$CHART" -n shared --reset-then-reuse-values --set gateway.enabled=true --set gateway.name=public --set 'gateway.hosts={repo.example.org}' --set gateway.timeouts.request=0s --set-json 'serve.tmp.volume={"ephemeral":{"volumeClaimTemplate":{"spec":{"accessModes":["ReadWriteOnce"],"resources":{"requests":{"storage":"1Gi"}}}}}}' --set gateway.listenerSet.enabled=true --set gateway.listenerSet.tlsSecret=certificate --wait --timeout 5m
kubectl -n shared get httproute/alvenia listenerset/alvenia
request shared /api/v1beta/organizations/default/repositories
