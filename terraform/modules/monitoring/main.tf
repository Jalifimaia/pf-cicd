resource "helm_release" "kube_prometheus_stack" {
  name       = "monitoring"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = var.chart_version
  namespace  = var.namespace
  timeout    = 900

  values = [yamlencode({
    prometheus = {
      prometheusSpec = {
        # toma los ServiceMonitor de cualquier namespace, no solo los del chart
        serviceMonitorSelectorNilUsesHelmValues = false
        retention                               = var.retention
        resources = {
          requests = { cpu = "100m", memory = "256Mi" }
        }
      }
    }
    grafana = {
      sidecar = {
        dashboards = {
          enabled         = true
          searchNamespace = "ALL"
        }
      }
    }
  })]

  set_sensitive = [{
    name  = "grafana.adminPassword"
    value = var.grafana_admin_password
  }]
}