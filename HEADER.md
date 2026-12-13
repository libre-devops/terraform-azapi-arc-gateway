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
