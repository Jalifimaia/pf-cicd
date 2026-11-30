variable "name" {
  description = "Nombre del namespace"
  type        = string
}

variable "labels" {
  description = "Labels del namespace"
  type        = map(string)
  default     = {}
}

variable "quota" {
  description = "Limites de recursos. null = sin cuota"
  type = object({
    cpu    = string
    memory = string
    pods   = string
  })
  default = null
}