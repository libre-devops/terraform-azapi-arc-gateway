# Minimal call: the gateway alone, in its own resource group, with no machines associated. Servers
# join it when they connect with azcmagent connect --gateway-id <the gateway_id output>.
locals {
  location     = lookup(var.regions, var.loc, "uksouth")
  rg_name      = "rg-${var.short}-${var.loc}-${terraform.workspace}-001"
  gateway_name = "arcgw-${var.short}-${var.loc}-${terraform.workspace}-001"
}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  cost_centre     = "1888/67"
  owner           = "platform@example.com"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 5.0"

  resource_groups = [{ name = local.rg_name, location = local.location, tags = module.tags.tags }]
}

module "arc_gateway" {
  source = "../../"

  name              = local.gateway_name
  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags
}
