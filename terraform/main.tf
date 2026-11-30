locals {
  common_labels = {
    "app.kubernetes.io/part-of" = "pf-cicd"
    "environment"               = var.environment
    "managed-by"                = "terraform"
  }
}

module "app_namespace" {
  source = "./modules/namespace"
  name   = var.app_namespace
  labels = local.common_labels
  quota  = var.app_quota
}

module "monitoring_namespace" {
  source = "./modules/namespace"
  name   = var.monitoring_namespace
  labels = local.common_labels
}

module "monitoring" {
  source                 = "./modules/monitoring"
  namespace              = module.monitoring_namespace.name
  grafana_admin_password = var.grafana_admin_password
}