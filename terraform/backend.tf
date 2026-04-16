terraform {
  backend "azurerm" {
    # resource_group_name, storage_account_name, container_name, key
    # are provided via -backend-config at `terraform init`. See README.
  }
}
