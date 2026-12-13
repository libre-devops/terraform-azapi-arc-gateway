<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

The fuller surface of the module: the gateway with its type, features, a bypass list and
timeouts, and the association of servers that are already connected. `machine_ids` is empty by default, because the
self-test has no Arc-enabled servers. To move servers onto the gateway, give their resource ids:

```hcl
machine_ids = [
  "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-prd-001/providers/Microsoft.HybridCompute/machines/web01",
]
```

Servers on agent 1.51 or later switch to the gateway on their own. Older agents also need
`azcmagent config set connection.type gateway` on the server. Removing a server from the list
clears its association, so set it to `azcmagent config set connection.type direct` first if it is
to stay connected (see the module README).

The environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run it
with `just e2e complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.14.0, < 3.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_arc_gateway"></a> [arc\_gateway](#module\_arc\_gateway) | ../../ | n/a |
| <a name="module_rg"></a> [rg](#module\_rg) | libre-devops/rg/azurerm | ~> 5.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/azurerm | ~> 4.0 |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from, for the DeployedBranch tag. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from, for the DeployedRepo tag. | `string` | `""` | no |
| <a name="input_gateway_bypass"></a> [gateway\_bypass](#input\_gateway\_bypass) | DNS host names whose traffic should not go through the gateway. | `list(string)` | <pre>[<br/>  "intranet.contoso.com"<br/>]</pre> | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short Azure region code used in resource names (for example uks). | `string` | `"uks"` | no |
| <a name="input_machine_ids"></a> [machine\_ids](#input\_machine\_ids) | Resource ids of Azure Arc-enabled servers already connected, to associate with the gateway. | `set(string)` | `[]` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to Azure region slugs. | `map(string)` | <pre>{<br/>  "eus": "eastus",<br/>  "euw": "westeurope",<br/>  "uks": "uksouth",<br/>  "ukw": "ukwest"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_endpoint"></a> [endpoint](#output\_endpoint) | The gateway's endpoint as ARM reports it. |
| <a name="output_endpoint_fqdn"></a> [endpoint\_fqdn](#output\_endpoint\_fqdn) | The gateway's host name, to allow through the firewall or proxy. |
| <a name="output_gateway_id"></a> [gateway\_id](#output\_gateway\_id) | Resource id of the Arc gateway: azcmagent connect --gateway-id, the Ansible role's azure\_arc\_gateway\_id, the Puppet module's azure\_arc::gateway\_id. |
| <a name="output_machine_association_ids"></a> [machine\_association\_ids](#output\_machine\_association\_ids) | Map of each associated machine id to its settings resource id. |
<!-- END_TF_DOCS -->
