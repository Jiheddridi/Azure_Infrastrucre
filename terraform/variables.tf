variable "resource_group_name" {
  description = "Nom du Resource Group Azure"
  type        = string
  default     = "rg-azuremaster"
  # default : valeur utilisée si non spécifiée dans tfvars
}

variable "location" {
  description = "Région Azure"
  type        = string
  default     = "francecentral"
}

variable "acr_name" {
  description = "Nom du Azure Container Registry"
  type        = string
  default     = "acrmaster2026"
}

variable "aks_name" {
  description = "Nom du cluster AKS"
  type        = string
  default     = "aks-master"
}
