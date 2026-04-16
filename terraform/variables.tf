variable "environment" {
  type        = string
  description = "Environment name (dev, prod)."
}

variable "location" {
  type        = string
  description = "Azure region."
  default     = "northeurope"
}

variable "project" {
  type        = string
  description = "Short project identifier used in resource names."
  default     = "challenge"
}

variable "aks_node_count" {
  type    = number
  default = 3
}

variable "aks_node_size" {
  type    = string
  default = "Standard_B2s"
}

variable "tags" {
  type    = map(string)
  default = {}
}
