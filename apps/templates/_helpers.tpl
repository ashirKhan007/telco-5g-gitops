{{- define "sync" -}}
syncPolicy:
  automated: {prune: true, selfHeal: true}
  syncOptions: [CreateNamespace=true, ServerSideApply=true, SkipDryRunOnMissingResource=true]
  # Some resources need the Prometheus Operator, which installs at the same time.
  retry:
    limit: 20
    backoff: {duration: 10s, factor: 1, maxDuration: 1m}
{{- end }}
