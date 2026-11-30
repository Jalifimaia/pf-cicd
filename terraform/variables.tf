variable "kubeconfig_path" {
  description = "Ruta al archivo kubeconfig"
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "Contexto de kubectl a usar"
  type        = string
  default     = "minikube"
}

variable "environment" {
  description = "Nombre del entorno (dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "app_namespace" {
  description = "Namespace donde se despliega la aplicacion"
  type        = string
  default     = "pf-app"
}

variable "monitoring_namespace" {
  description = "Namespace del stack de monitoreo"
  type        = string
  default     = "monitoring"
}

variable "app_quota" {
  description = "Limites de recursos para el namespace de la app"
  type = object({
    cpu    = string
    memory = string
    pods   = string
  })
  default = {
    cpu    = "2"
    memory = "2Gi"
    pods   = "15"
  }
}

variable "grafana_admin_password" {
  description = "Password del usuario admin de Grafana"
  type        = string
  sensitive   = true
}