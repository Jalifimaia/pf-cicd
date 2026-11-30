output "app_namespace" {
  description = "Namespace de la aplicacion"
  value       = module.app_namespace.name
}

output "monitoring_namespace" {
  description = "Namespace del monitoreo"
  value       = module.monitoring_namespace.name
}

output "grafana_access" {
  description = "Comando para acceder a Grafana"
  value       = "kubectl port-forward -n ${module.monitoring_namespace.name} svc/monitoring-grafana 3001:80"
}