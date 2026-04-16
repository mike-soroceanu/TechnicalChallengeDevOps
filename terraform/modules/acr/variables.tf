variable "name_suffix" {
  type = string
}

variable "suffix" {
  type        = string
  description = "Short random hex suffix for globally-unique registry name."
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
