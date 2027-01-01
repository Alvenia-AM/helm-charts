<!-- SPDX-License-Identifier: EUPL-1.2 -->
# alvenia

Installs [Alvenia](https://github.com/Alvenia-AM/alvenia), the European artifact repository manager, on Kubernetes: `serve` (repositories, API and web interface), `worker` (cleanup and key renewal), and the schema migrations of each upgrade. Every setting is described in [values.yaml](values.yaml).

## Before installing

You need Kubernetes 1.30 or later, and:

- **A PostgreSQL database.** The chart embeds none: use a managed one, or an operator such as [CloudNativePG](https://cloudnative-pg.io).
- **A place for the artifacts.** An S3 bucket, recommended as soon as you run several instances, or a volume.
- **The sealing keys.** Alvenia encrypts the names of accounts and the storage secrets in its database. Create the keys once, in the namespace of the release:

```sh
kubectl create secret generic alvenia-keys --from-literal=kek-1="$(head -c 32 /dev/urandom | base64)" --from-literal=index-1="$(head -c 32 /dev/urandom | base64)"
```

**Keep a copy of this Secret apart from the database backups: without it, the sealed values are lost for good.** The chart never generates it, so that no reinstallation can replace it.

## Installing

```sh
kubectl create secret generic alvenia-database --from-literal=url='postgres://alvenia:<password>@postgres:5432/alvenia'
```

```sh
helm install alvenia oci://ghcr.io/alvenia-am/charts/alvenia --set keys.existingSecret=alvenia-keys --set database.existingSecret=alvenia-database
```

With CloudNativePG, the operator already keeps the connection string: set `database.existingSecret` to `<cluster>-app` and `database.existingSecretKey` to `uri`. `database.url` takes the string itself, which then also stays in the values of the release.

Then create the first platform administrator; the password is read from the standard input:

```sh
kubectl exec -i deploy/alvenia-serve -- /alvenia create-admin admin
```

To have the chart create it, for instance with GitOps, put the password in a Secret and set `admin.existingSecret` to its name. A Job then creates the account `admin.name`, only when Alvenia has no platform administrator yet: changing the Secret later does not change the password.

## Storing the artifacts

Blob stores are declared in Alvenia, by its web interface or its API; the chart only provides the volume of those of type file.

| Storage                 | Values                                  | Consequence                                                        |
|-------------------------|-----------------------------------------|--------------------------------------------------------------------|
| S3                      | `persistence.enabled: false`            | instances on any node; blob stores of type file are refused        |
| Volume, `ReadWriteMany` | `persistence.accessMode: ReadWriteMany` | instances on any node; needs a storage class offering this mode    |
| Volume, `ReadWriteOnce` | the default                             | every pod on one node, stopped before an upgrade: a short downtime |

`helm uninstall` keeps the volume claim, and a release installed again under the same name finds it back. Delete it by hand to delete the artifacts.

Alvenia first writes every upload whole to its temporary directory, and so does it with what the proxies download. By default, that directory is on the disk of the node, without a limit: a few large files can fill it, and make Kubernetes evict other pods. Three settings prevent it:

- `maxUpload` refuses the uploads above a size;
- `serve.tmp.sizeLimit` evicts the pod of Alvenia alone when the directory outgrows it, which interrupts its requests;
- `serve.tmp.volume` moves the directory to a volume of its own:

```yaml
serve:
  tmp:
    volume:
      ephemeral:
        volumeClaimTemplate:
          spec:
            accessModes: [ReadWriteOnce]
            resources:
              requests:
                storage: 50Gi
```

## Exposing it

The web interface needs HTTPS: its session cookie is never sent over plain HTTP. Alvenia itself serves plain HTTP, so what stands in front of it ends the TLS.

**With the [Gateway API](https://gateway-api.sigs.k8s.io/)**, set `gateway.enabled`, `gateway.name`, `gateway.namespace` and `gateway.hosts`: the chart attaches an HTTPRoute to that Gateway. The certificate comes from one of two places:

- a listener the Gateway already has, which `gateway.sectionName` can designate;
- a ListenerSet, with `gateway.listenerSet.enabled` and `gateway.listenerSet.tlsSecret`: the release brings its own HTTPS listeners and certificate. It needs Gateway API 1.5, a controller supporting it, and a Gateway whose `allowedListeners` accepts the namespace of the release.

**With an Ingress**, set `ingress.enabled`, `ingress.hosts` and `ingress.tls`. Kubernetes [has frozen this API and recommends Gateway instead](https://kubernetes.io/docs/concepts/services-networking/ingress/), without plans to remove it. Both can be enabled at once, to move from one to the other.

Either way, check three settings of your controller, whose names differ from one to another:

- no limit on the size of a request body, as image layers and packages can weigh gigabytes;
- no buffering of requests and responses, and timeouts of several minutes;
- the `Upgrade` and `Connection` headers passed on `/ws`, the WebSocket that refreshes the pages.

No session affinity is needed.

## Running several instances

Set `serve.replicaCount`, or `serve.autoscaling.enabled` to follow the CPU, which needs the [metrics server](https://github.com/kubernetes-sigs/metrics-server). A disruption budget lets a node drain stop one instance at a time. The worker stays a single instance.

Unless a `ReadWriteOnce` volume holds them together, the instances of `serve` prefer a node each; `affinity` overrides it.

Each pod opens up to as many connections to PostgreSQL as its node has processors, and at least 4. To keep below the limit of the database, add `pool_max_conns` to the connection string, such as `postgres://...?pool_max_conns=10`: count it once per instance of `serve`, once for the worker, and leave room for the pods replaced during an upgrade.

## Upgrading

`helm upgrade` runs `alvenia migrate --pre`, replaces the pods, then runs `alvenia migrate --post`, which retries until the instances of the previous version are gone.

**The post-migrations are the point of no return**: once applied, `helm rollback` brings back a version that may no longer read the database. To keep a way back, set `migrations.post: false`, and run them when the new version is there to stay:

```sh
kubectl exec deploy/alvenia-serve -- /alvenia migrate --post
```

A Secret you created yourself is read when a pod starts: after changing one, run `kubectl rollout restart deploy/alvenia-serve deploy/alvenia-worker`.
