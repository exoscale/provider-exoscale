# PostgreSQL application connection Secret

This Crossplane 2 example creates a PostgreSQL service, an `application`
database, and an `application` user. It publishes their connection details in
`application-postgres-connection` in the composite resource's namespace.

The service, database, and user keep separate connection Secrets. The
Composition builds fresh `uri` and `jdbc-uri` values for the application
database and user. It does not copy the service's `defaultdb` URI or
administrator credentials. The credential-free `uri` uses the separate
`username` and `password` keys. The JDBC URI includes the application
credentials with query escaping.

## Run

Install and configure this provider with a default `ClusterProviderConfig`
as described in the repository README. Use a provider build containing the
DBaaS connection-secret aliases.

These commands provision billable Exoscale resources. The example disables
termination protection so deleting the composite also deletes the service.
Choose a unique `metadata.name` for the service in your organisation and zone.

From the repository root:

```sh
kubectl apply -f examples/namespaced/dbaas/composition/functions.yaml
kubectl wait function function-go-templating function-auto-ready --for=condition=Healthy --timeout=5m
kubectl apply -f examples/namespaced/dbaas/composition/definition.yaml
kubectl wait xrd postgresqls.example.exoscale.ch --for=condition=Established --timeout=1m
kubectl apply -f examples/namespaced/dbaas/composition/composition.yaml
kubectl apply -f examples/namespaced/dbaas/composition/postgresql.yaml
kubectl wait postgresql.example.exoscale.ch/application-postgres -n default --for=condition=Ready --timeout=30m
```

Until all connection details are available, the application Secret is empty
and the composite stays unready. The Secret then contains `endpoint`, `host`,
`port`, `clusterCA`, `dbname`, `username`, `password`, `uri`, and `jdbc-uri`.
Mount `clusterCA` when your client needs the service's CA certificate.

An application can read individual values with `secretKeyRef`.

## Check locally

The unit test renders the same template using the provider's actual
connection-detail callbacks. It checks startup, missing credentials, a
non-default database, and escaping of application credentials:

```sh
go test ./config -run TestDBAASApplicationComposition -v
```

## Clean up

```sh
kubectl delete -f examples/namespaced/dbaas/composition/postgresql.yaml
```

Wait for its managed resources to disappear before removing the provider,
Composition, or definition, so the provider can finish deleting cloud resources.
