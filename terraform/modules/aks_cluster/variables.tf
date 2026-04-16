variable "name_suffix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "node_count" {
  type    = number
  default = 3
}

variable "node_size" {
  type    = string
  default = "Standard_B2s"
}

variable "service_cidr" {
  type    = string
  default = "10.1.0.0/16"
}

variable "dns_service_ip" {
  type    = string
  default = "10.1.0.10"
}

variable "tags" {
  type    = map(string)
  default = {}
}
