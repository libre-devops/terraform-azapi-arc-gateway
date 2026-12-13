<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform AzAPI Arc Gateway

An **Azure Arc gateway** as code: one endpoint for Arc-enabled servers to reach Azure through, so a
firewall or proxy allows a handful of URLs instead of the full Arc list. The module creates the
gateway and, optionally, moves servers that are already connected onto it, through the
[Azure/azapi](https://registry.terraform.io/providers/Azure/azapi/latest) provider.

[![CI](https://github.com/libre-devops/terraform-azapi-arc-gateway/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azapi-arc-gateway/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azapi-arc-gateway?sort=semver&label=release)](https://github.com/libre-devops/terraform-azapi-arc-gateway/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![Licence](https://img.shields.io/github/license/libre-devops/terraform-azapi-arc-gateway)](./LICENSE)

---

The `azurerm` provider has no resource for an Arc gateway, so both parts are azapi:

| What | ARM resource | How the module manages it |
|---|---|---|
| The gateway | `Microsoft.HybridCompute/gateways` | `azapi_resource` |
| A server's association with it | `Microsoft.HybridCompute/settings`, named `default`: an extension resource on each machine, with the gateway id at `properties.gatewayProperties.gatewayResourceId` | `azapi_update_resource`, cleared on destroy by an `azapi_resource_action` |

A machine's settings resource is not created or deleted (Microsoft's CLI only reads and updates
it, and ARM offers no DELETE for it), so the module updates it in place. Taking a machine out of
`machine_ids`, or destroying the module, puts it back with no gateway (a PUT with
`gatewayResourceId` null, as Learn's CLI removal step sends), before the gateway itself is deleted. Set `disassociate_on_destroy = false` to leave associations as they are.

## Usage

```hcl
module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 5.0"

  resource_groups = [{ name = local.rg_name, location = "uksouth", tags = module.tags.tags }]
}

module "arc_gateway" {
  source  = "libre-devops/arc-gateway/azapi"
  version = "~> 1.0"

  name              = "arcgw-ldo-uks-prd-001"
  resource_group_id = module.rg.ids[local.rg_name]
  location          = "uksouth"
  tags              = module.tags.tags

  # Servers already connected, to move onto the gateway. Servers still to be onboarded join it when
  # they connect, with azcmagent connect --gateway-id.
  machine_ids = [
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-prd-001/providers/Microsoft.HybridCompute/machines/web01",
  ]
}

output "arc_gateway_id" {
  value = module.arc_gateway.id
}

output "arc_gateway_endpoint_fqdn" {
  value = module.arc_gateway.endpoint_fqdn
}
```

The region decides only where the gateway resource and its metadata live: servers reach the
gateway through Azure Front Door's global edge, and any Arc-enabled server in the same tenant can
use it, whatever its region or subscription.

## URLs to allow

With a gateway, Microsoft Learn's
[Arc gateway page](https://learn.microsoft.com/en-us/azure/azure-arc/servers/arc-gateway) lists
these as the URLs servers need, which it counts as seven endpoints:

| URL | Purpose (as Learn gives it) |
|---|---|
| `<prefix>.gw.arc.azure.com` | The gateway itself: the module's `endpoint_fqdn` output |
| `management.azure.com` | Azure Resource Manager control channel |
| `login.microsoftonline.com`, `<region>.login.microsoft.com` | Microsoft Entra ID, for access tokens |
| `gbl.his.arc.azure.com` | The cloud service endpoint the Arc agents talk to |
| `<region>.his.arc.azure.com` | The Arc core control channel |
| `packages.microsoft.com` | Connecting Linux servers |
| `download.microsoft.com` | The Windows installation package |

Some scenarios still need endpoints of their own, allowed in the proxy alongside the gateway:

| Scenario | Also allow |
|---|---|
| Azure Arc-enabled data services | `*.ods.opinsights.azure.com`, `*.oms.opinsights.azure.com`, `*.monitoring.azure.com` |
| Azure Monitor Agent | `<log-analytics-workspace-id>.ods.opinsights.azure.com` |
| Azure Key Vault certificate sync | `<vault-name>.vault.azure.net` |
| Azure Automation Hybrid Runbook Worker extension | `*.azure-automation.net` |
| Windows OS Update extension and Azure Update Manager | Everything [Windows Update needs](https://learn.microsoft.com/en-us/windows/privacy/manage-windows-11-endpoints) |
| Microsoft Defender | Everything [Defender for Endpoint needs](https://learn.microsoft.com/en-us/defender-endpoint/configure-device-connectivity) |

SSH for Arc, Extended Security Updates and the Azure extension for SQL Server need nothing more.
Learn says the gateway will cover more endpoints over time, so check the page again before
building a firewall change on this table.

## Onboarding servers through the gateway

A server joins a gateway when it connects (`azcmagent connect --gateway-id <the gateway's
resource id>`). Both libre-devops onboarding roles pass it, so the module's `id` output, exported
from your root module as above, is all they need:

[`libre_devops.azure_arc`](https://github.com/libre-devops/ansible-role-azure-arc) (Ansible), per
group or per host:

```yaml
# group_vars/arc_production.yml
azure_arc_subscription_id: 00000000-0000-0000-0000-000000000000
azure_arc_resource_group: rg-arc-prd-uks
azure_arc_location: uksouth
azure_arc_gateway_id: /subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-prd-001/providers/Microsoft.HybridCompute/gateways/arcgw-ldo-uks-prd-001
```

or straight from the Terraform output:

```bash
ansible-playbook -i inventory/hosts.yml playbook.yml \
  -e "azure_arc_gateway_id=$(terraform -chdir=infra output -raw arc_gateway_id)"
```

[`libredevops-azure_arc`](https://github.com/libre-devops/puppet-azure-arc) (Puppet), at any level
of the Hiera hierarchy:

```yaml
# data/environment/production.yaml
azure_arc::subscription_id: 00000000-0000-0000-0000-000000000000
azure_arc::resource_group: rg-arc-prd-uks
azure_arc::location: uksouth
azure_arc::gateway_id: /subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-prd-001/providers/Microsoft.HybridCompute/gateways/arcgw-ldo-uks-prd-001
```

Both pass the gateway only when they connect a server. A server they connected before the gateway
existed stays on its direct connection on later runs, so move those with this module's
`machine_ids` instead.

## Servers that are already connected

`machine_ids` takes the resource ids of Arc-enabled servers. For each, the module reads the
machine's settings resource and writes the gateway's id into it, and every later plan reads it
again, so an association changed in the portal shows as drift.

- **Agent version.** Agents 1.51 and later switch to the gateway on their own once associated.
  Older agents also need `azcmagent config set connection.type gateway` on the server.
- **Check it took.** On the server, `azcmagent show` reports `Using HTTPS Proxy` as
  `http://localhost:40343` (the Arc proxy), and `azcmagent check` reports `connection.type` as the
  gateway with every URL reachable.
- **Taking a server off.** Microsoft's order is to set the server to
  `azcmagent config set connection.type direct` first, then remove the association, which the
  module does when the machine leaves `machine_ids`. On a direct connection the server needs every
  [Arc endpoint](https://learn.microsoft.com/en-us/azure/azure-arc/network-requirements-consolidated)
  allowed again.
- **Keys.** Machines are tracked by their id in lower case, so writing an id in another case is not
  a different machine. A machine deleted from Azure is dropped from state on the next plan; take it
  out of `machine_ids` too.

## Before you apply

- **Limits.** Five Arc gateways per subscription. Microsoft's planning rule is about 2,000
  Arc-enabled servers per gateway per region (Learn's formula for a mix of servers, Kubernetes
  clusters and Azure Local instances is on the same page). The module warns past 2,000 associated
  machines, but cannot count servers that joined with `--gateway-id`.
- **Public cloud only.** The gateway serves connectivity in the Azure public cloud only.
- **No proxy bypass on the server.** `azcmagent config set proxy.bypass` does not work with a
  gateway. The API's own `gatewayBypass` (`gateway_bypass` here) is newer than Learn's page, which
  does not describe it yet, so test it before relying on it.
- **TLS inspection.** Microsoft does not recommend the gateway behind a proxy that terminates or
  inspects TLS. If yours does, exempt `<prefix>.gw.arc.azure.com` from inspection.
- **Private endpoints.** Learn's onboarding steps for a gateway use the Public Endpoint
  connectivity method. For private endpoints, see
  [terraform-azurerm-arc-private-link-scope](https://github.com/libre-devops/terraform-azurerm-arc-private-link-scope)
  instead.
- **Permissions.** The built-in **Arc Gateway Manager** role covers both parts: reading, writing
  and deleting gateways, and reading and writing machines' settings
  (`Microsoft.HybridCompute/gateways/read`, `write` and `delete`, `settings/read` and `write`).
  Contributor does too. The identity needs it on the gateway's resource group and on the machines,
  wherever they are.
- **Resource provider.** `Microsoft.HybridCompute` must be registered on the gateway's
  subscription, as it already is wherever Arc-enabled servers run. The examples ask azurerm to
  register it.
- **Timing.** Microsoft says a gateway generally takes about 10 minutes to create and up to 5 to
  delete. azapi's default timeouts (30 minutes) cover both; `timeouts` changes them.
- **Replacing the gateway.** A new name, location or resource group replaces the gateway: Terraform
  deletes it and creates another, and servers using it lose it in between. The associations this
  module manages are written with the new gateway's id. Learn does not say whether ARM refuses to
  delete a gateway that servers still use.
- **Cost.** Microsoft's Azure Arc pricing page does not mention the gateway. Check it before you
  rely on the gateway being free.
- **Not yet applied to a real subscription.** The plan-time tests prove what the module sends; they
  cannot prove what ARM accepts. Run the minimal example in a test subscription first, and open an
  issue with anything ARM refuses.

## API versions

Both api-versions are variables, so a root module can move one without waiting for a release.

| Variable | Default | Used for |
|---|---|---|
| `gateway_api_version` | `2026-09-01` | `Microsoft.HybridCompute/gateways` |
| `settings_api_version` | `2026-09-01` | `Microsoft.HybridCompute/settings` (the associations) |

`2026-09-01` is the newest version that is not a preview, is in Microsoft's published REST
specification, and is known to azapi 2.14's embedded schema. ARM also lists `2026-12-01`, but no
specification for it is published yet, and azapi 2.14 (the newest release) refuses it at plan while
`schema_validation_enabled` is true. To try it, set the version with
`schema_validation_enabled = false`, and ARM validates the body on the PUT instead.
`gateway_bypass` needs `2026-06-04-preview` or later (`2026-07-15` without `-preview`).

## What the module enforces

At plan: the gateway name (the API's pattern), a resource group id with a subscription GUID, a
region name, `Public` as the type, non-empty and distinct features, bypass entries that are DNS
host names (no scheme, port, path or wildcard), listed once, on an api-version that has
`gatewayBypass`, Arc server ids for `machine_ids` with no machine listed twice in any case,
api-version shapes, retry patterns that compile, and duration-shaped timeouts.

Three `check` blocks warn after plan and apply without failing: a gateway that has not finished
provisioning, a gateway for which ARM reports no endpoint, and more than 2,000 associated machines.

## Examples

- [`examples/minimal`](./examples/minimal) - the gateway alone, in its own resource group.
- [`examples/complete`](./examples/complete) - the gateway with a bypass list and timeouts, and an
  optional list of servers to associate.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, and `just docs`. Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.14.0, < 3.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | >= 2.14.0, < 3.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azapi_resource.this](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |
| [azapi_resource_action.machine_disassociation](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource_action) | resource |
| [azapi_update_resource.machine_association](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/update_resource) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_allowed_features"></a> [allowed\_features](#input\_allowed\_features) | Features the gateway is enabled for (properties.allowedFeatures). Microsoft publishes no list of<br/>feature names: the REST examples, the az arcgateway CLI's default and the Azure Verified Module all<br/>use ["*"], every feature, which is the default here. | `list(string)` | <pre>[<br/>  "*"<br/>]</pre> | no |
| <a name="input_disassociate_on_destroy"></a> [disassociate\_on\_destroy](#input\_disassociate\_on\_destroy) | What happens to a machine's association when Terraform stops managing it (the machine leaves<br/>machine\_ids, or the module is destroyed). ARM has no DELETE for a machine's settings resource, so<br/>the module clears it with a PUT instead.<br/><br/>- true (default): PUT the settings back with no gateway, as Learn's CLI removal step does. Destroying the<br/>  module clears every association before the gateway is deleted. Microsoft's removal steps set the<br/>  machine to `azcmagent config set connection.type direct` first, and the machine then needs every<br/>  Arc endpoint allowed (see the README).<br/>- false: leave the association as it is, for a machine handed to another configuration. Destroying<br/>  the whole module then deletes the gateway with machines still pointing at it. | `bool` | `true` | no |
| <a name="input_gateway_api_version"></a> [gateway\_api\_version](#input\_gateway\_api\_version) | api-version for Microsoft.HybridCompute/gateways. 2026-09-01 is the newest version that is not a<br/>preview, is in Microsoft's published REST specification, and is known to azapi 2.14's embedded<br/>schema. ARM also lists 2026-12-01, which has no published specification yet and which azapi 2.14<br/>refuses while schema\_validation\_enabled is true. | `string` | `"2026-09-01"` | no |
| <a name="input_gateway_bypass"></a> [gateway\_bypass](#input\_gateway\_bypass) | DNS host names whose traffic should not go through the gateway (properties.gatewayBypass), in<br/>api-versions 2026-06-04-preview and later (2026-07-15 is the first that is not a preview). null<br/>(default) leaves the property out of the body; [] sends an empty list. Each entry must be a host<br/>name such as intranet.contoso.com, as the API requires: no scheme, port, path or wildcard.<br/>Microsoft Learn's Arc gateway page does not describe it yet, and says the agent's own proxy bypass<br/>(azcmagent config set proxy.bypass) does not work with a gateway. | `list(string)` | `null` | no |
| <a name="input_gateway_type"></a> [gateway\_type](#input\_gateway\_type) | The gateway's type (properties.gatewayType). Public is the only value the API defines. | `string` | `"Public"` | no |
| <a name="input_location"></a> [location](#input\_location) | Azure region for the gateway resource, such as uksouth or "UK South". It decides only where the<br/>gateway's control plane and metadata live: machines reach the gateway through Azure Front Door's<br/>global edge wherever they are, and a machine in any region can use it. | `string` | n/a | yes |
| <a name="input_machine_ids"></a> [machine\_ids](#input\_machine\_ids) | Resource ids of Azure Arc-enabled servers already connected, to associate with the gateway through<br/>each machine's settings resource. Machines being onboarded need not be listed: they join the gateway<br/>when they connect with azcmagent connect --gateway-id. Agents 1.51 and later switch to the gateway on<br/>their own; older agents also need `azcmagent config set connection.type gateway` on the machine.<br/>Removing a machine clears its association when disassociate\_on\_destroy is true. | `set(string)` | `[]` | no |
| <a name="input_name"></a> [name](#input\_name) | Name of the Arc gateway. Letters, digits, hyphens, underscores and full stops, as the API allows. | `string` | n/a | yes |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | Resource id of the resource group to create the gateway in (pass the rg module's ids output). | `string` | n/a | yes |
| <a name="input_retry_error_message_regex"></a> [retry\_error\_message\_regex](#input\_retry\_error\_message\_regex) | Error messages that make azapi retry a request, as regular expressions: throttling and an operation already running on the same resource by default. Set null to turn retries off. | `list(string)` | <pre>[<br/>  "(?i)too many requests",<br/>  "(?i)AnotherOperationInProgress",<br/>  "(?i)another operation is in progress"<br/>]</pre> | no |
| <a name="input_schema_validation_enabled"></a> [schema\_validation\_enabled](#input\_schema\_validation\_enabled) | Whether azapi validates the gateway's type and body against the schema embedded in the provider at<br/>plan. That schema only knows the api-versions its azapi release shipped with (up to 2026-09-01 in<br/>azapi 2.14), and azapi refuses any other. To use a newer gateway\_api\_version, upgrade azapi or set<br/>this to false, and ARM validates the body on the PUT instead. The machine associations are<br/>azapi\_update\_resource and azapi\_resource\_action, which azapi does not validate. | `bool` | `true` | no |
| <a name="input_settings_api_version"></a> [settings\_api\_version](#input\_settings\_api\_version) | api-version for Microsoft.HybridCompute/settings, the machines' settings resources that hold the association. Defaults to 2026-09-01, the same as the gateway, for the same reasons. | `string` | `"2026-09-01"` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to the gateway. A machine's settings resource takes no tags. | `map(string)` | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for every azapi resource the module manages, as durations such as "30m". Unset keys keep azapi's defaults (30 minutes). Microsoft says a gateway generally takes about 10 minutes to create and up to 5 to delete. | <pre>object({<br/>    create = optional(string)<br/>    read   = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_endpoint"></a> [endpoint](#output\_endpoint) | The gateway's endpoint as ARM reports it (properties.gatewayEndpoint), of the form `<prefix>.gw.arc.azure.com`. Allow it through the firewall or proxy with the other URLs the README lists. |
| <a name="output_endpoint_fqdn"></a> [endpoint\_fqdn](#output\_endpoint\_fqdn) | The host name in endpoint, in lower case and without any scheme or path, ready for a firewall or proxy allow list. |
| <a name="output_id"></a> [id](#output\_id) | Resource id of the Arc gateway: the value for azcmagent connect --gateway-id, the Ansible role's azure\_arc\_gateway\_id and the Puppet module's azure\_arc::gateway\_id. |
| <a name="output_machine_association_ids"></a> [machine\_association\_ids](#output\_machine\_association\_ids) | Map of each machine id in machine\_ids, as given, to the id of its settings resource that holds the association (`<machine id>/providers/Microsoft.HybridCompute/settings/default`). |
| <a name="output_name"></a> [name](#output\_name) | Name of the Arc gateway. |
<!-- END_TF_DOCS -->
