variable "subscription_id" {
  type        = string
  description = "Azure subscription id (passed by scripts/deploy.sh)"
}

variable "location" {
  type    = string
  default = "southeastasia"
}

variable "aks_vm_size" {
  type        = string
  default     = "Standard_FX2ms_v2"
  description = "Burstable B-series sizes are not offered in this subscription and region"
}

variable "aks_node_count" {
  type    = number
  default = 2
}

variable "pg_sku" {
  type    = string
  default = "GP_Standard_D2s_v3"
}
