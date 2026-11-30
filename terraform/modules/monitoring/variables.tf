variable "namespace" {
  description = "Namespace donde se instala el stack"
  type        = string
}

variable "chart_version" {
  description = "Version del chart kube-prometheus-stack"
  type        = string
  default     = "93.11.0"
}

variable "retention" {
  description = "Dias de retencion de metricas en Prometheus"
  type        = string
  default     = "3d"
}

variable "grafana_admin_password" {
  description = "Password del admin de Grafana"
  type        = string
  sensitive   = true
}