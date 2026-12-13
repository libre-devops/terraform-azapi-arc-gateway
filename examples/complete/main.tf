# Complete call: the gateway with its type, features, a bypass list and timeouts, and the servers to
# associate. machine_ids is empty unless set, because the self-test has no Arc-enabled servers; set it
# to the resource ids of servers already connected to move them onto the gateway. Servers still to be
# onboarded join it with --gateway-id instead.
locals {
  location     = lookup(var.regions, var.loc, "uksouth")
  rg_name      = "rg-${var.short}-${var.loc}-${terraform.workspace}-002"
  gateway_name = "arcgw-${var.short}-${var.loc}-${terraform.workspace}-002"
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

  gateway_type     = "Public"
  allowed_features = ["*"]

  # Traffic to these hosts does not go through the gateway.
  gateway_bypass = var.gateway_bypass

  # Servers already connected, moved onto the gateway. Removing one clears its association.
  machine_ids             = var.machine_ids
  disassociate_on_destroy = true

  timeouts = {
    create = "30m"
    delete = "15m"
  }
}
