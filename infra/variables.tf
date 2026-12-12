variable "subscription_id" {
  type        = string
  description = "Azure subscription id (scripts/deploy.sh passes it)"
}

variable "location" {
  type    = string
  default = "southeastasia"
}

variable "aks_vm_size" {
  type        = string
  default     = "Standard_FX2ms_v2"
  description = "B-series and most D-series sizes are not offered in this subscription and region"
}

variable "pg_sku" {
  type    = string
  default = "GP_Standard_D2ds_v4"
}
