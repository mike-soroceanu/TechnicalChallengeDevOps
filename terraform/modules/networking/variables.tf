variable "name_suffix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "vnet_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "aks_subnet_cidr" {
  type    = string
  default = "10.0.0.0/22"
}

variable "blackbox_subnet_cidr" {
  type    = string
  default = "10.0.10.0/24"
}

variable "tags" {
  type    = map(string)
  default = {}
}
