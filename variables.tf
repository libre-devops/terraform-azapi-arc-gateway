variable "allowed_features" {
  description = <<DESC
Features the gateway is enabled for (properties.allowedFeatures). Microsoft publishes no list of
feature names: the REST examples, the az arcgateway CLI's default and the Azure Verified Module all
use ["*"], every feature, which is the default here.
DESC
  type        = list(string)
  default     = ["*"]
  nullable    = false

  validation {
    condition     = length(var.allowed_features) > 0
    error_message = "allowed_features must name at least one feature; [\"*\"] (the default) enables them all."
  }

  validation {
    condition     = alltrue([for f in var.allowed_features : length(trimspace(f)) > 0 && trimspace(f) == f])
    error_message = "allowed_features entries must not be empty or carry leading or trailing spaces."
  }

  validation {
    condition     = length(distinct(var.allowed_features)) == length(var.allowed_features)
    error_message = "allowed_features lists the same feature twice."
  }
}

variable "disassociate_on_destroy" {
  description = <<DESC
What happens to a machine's association when Terraform stops managing it (the machine leaves
machine_ids, or the module is destroyed). ARM has no DELETE for a machine's settings resource, so
the module clears it with a PUT instead.

- true (default): PUT the settings back with no gateway, as Learn's CLI removal step does. Destroying the
  module clears every association before the gateway is deleted. Microsoft's removal steps set the
  machine to `azcmagent config set connection.type direct` first, and the machine then needs every
  Arc endpoint allowed (see the README).
- false: leave the association as it is, for a machine handed to another configuration. Destroying
  the whole module then deletes the gateway with machines still pointing at it.
DESC
  type        = bool
  default     = true
  nullable    = false
}

variable "gateway_api_version" {
  description = <<DESC
api-version for Microsoft.HybridCompute/gateways. 2026-09-01 is the newest version that is not a
preview, is in Microsoft's published REST specification, and is known to azapi 2.14's embedded
schema. ARM also lists 2026-12-01, which has no published specification yet and which azapi 2.14
refuses while schema_validation_enabled is true.
DESC
  type        = string
  default     = "2026-09-01"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.gateway_api_version))
    error_message = "gateway_api_version must be an api-version such as 2026-09-01 or 2026-06-16-preview."
  }
}

variable "gateway_bypass" {
  description = <<DESC
DNS host names whose traffic should not go through the gateway (properties.gatewayBypass), in
api-versions 2026-06-04-preview and later (2026-07-15 is the first that is not a preview). null
(default) leaves the property out of the body; [] sends an empty list. Each entry must be a host
name such as intranet.contoso.com, as the API requires: no scheme, port, path or wildcard.
Microsoft Learn's Arc gateway page does not describe it yet, and says the agent's own proxy bypass
(azcmagent config set proxy.bypass) does not work with a gateway.
DESC
  type        = list(string)
  default     = null

  # Dates in yyyy-mm-dd order sort as text, so the earlier of the two sorts first.
  validation {
    condition     = var.gateway_bypass == null || sort([substr(var.gateway_api_version, 0, 10), "2026-06-04"])[0] == "2026-06-04"
    error_message = "gateway_bypass needs gateway_api_version 2026-06-04-preview or later (2026-07-15 or later without -preview); older api-versions have no gatewayBypass."
  }

  validation {
    condition = var.gateway_bypass == null || alltrue([
      for h in coalesce(var.gateway_bypass, []) :
      length(h) <= 253 && can(regex("^([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)(\\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$", h))
    ])
    error_message = "gateway_bypass entries must be DNS host names, such as intranet.contoso.com: labels of letters, digits and hyphens separated by dots, with no scheme, port, path or wildcard."
  }

  validation {
    condition     = var.gateway_bypass == null || length(distinct([for h in coalesce(var.gateway_bypass, []) : lower(h)])) == length(coalesce(var.gateway_bypass, []))
    error_message = "gateway_bypass lists the same host name twice (host names are compared without regard to case)."
  }
}

variable "gateway_type" {
  description = "The gateway's type (properties.gatewayType). Public is the only value the API defines."
  type        = string
  default     = "Public"
  nullable    = false

  validation {
    condition     = contains(["Public"], var.gateway_type)
    error_message = "gateway_type must be Public, the only type the Microsoft.HybridCompute/gateways API defines."
  }
}

variable "location" {
  description = <<DESC
Azure region for the gateway resource, such as uksouth or "UK South". It decides only where the
gateway's control plane and metadata live: machines reach the gateway through Azure Front Door's
global edge wherever they are, and a machine in any region can use it.
DESC
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*$", lower(replace(var.location, " ", ""))))
    error_message = "location must be an Azure region name such as uksouth or \"UK South\"."
  }
}

variable "machine_ids" {
  description = <<DESC
Resource ids of Azure Arc-enabled servers already connected, to associate with the gateway through
each machine's settings resource. Machines being onboarded need not be listed: they join the gateway
when they connect with azcmagent connect --gateway-id. Agents 1.51 and later switch to the gateway on
their own; older agents also need `azcmagent config set connection.type gateway` on the machine.
Removing a machine clears its association when disassociate_on_destroy is true.
DESC
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition = alltrue([
      for id in var.machine_ids :
      can(regex("(?i)^/subscriptions/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/resourceGroups/[^/]+/providers/Microsoft\\.HybridCompute/machines/[^/]+$", id))
    ])
    error_message = "Each machine_ids entry must be an Azure Arc-enabled server's resource id: /subscriptions/<subscription id>/resourceGroups/<group>/providers/Microsoft.HybridCompute/machines/<name>."
  }

  validation {
    condition     = length(distinct([for id in var.machine_ids : lower(id)])) == length(var.machine_ids)
    error_message = "machine_ids lists the same machine twice (ARM ids are compared without regard to case)."
  }
}

variable "name" {
  description = "Name of the Arc gateway. Letters, digits, hyphens, underscores and full stops, as the API allows."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must contain only letters, digits, hyphens, underscores and full stops (the API's pattern)."
  }
}

variable "resource_group_id" {
  description = "Resource id of the resource group to create the gateway in (pass the rg module's ids output)."
  type        = string

  validation {
    condition     = can(regex("(?i)^/subscriptions/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/resourceGroups/[^/]+$", var.resource_group_id))
    error_message = "resource_group_id must be a resource group id: /subscriptions/<subscription id>/resourceGroups/<name>."
  }
}

variable "retry_error_message_regex" {
  description = "Error messages that make azapi retry a request, as regular expressions: throttling and an operation already running on the same resource by default. Set null to turn retries off."
  type        = list(string)
  default     = ["(?i)too many requests", "(?i)AnotherOperationInProgress", "(?i)another operation is in progress"]

  validation {
    condition     = var.retry_error_message_regex == null || alltrue([for r in coalesce(var.retry_error_message_regex, []) : length(r) > 0 && can(regexall(r, ""))])
    error_message = "retry_error_message_regex entries must be non-empty regular expressions in RE2 syntax, which Terraform and azapi both use."
  }
}

variable "schema_validation_enabled" {
  description = <<DESC
Whether azapi validates the gateway's type and body against the schema embedded in the provider at
plan. That schema only knows the api-versions its azapi release shipped with (up to 2026-09-01 in
azapi 2.14), and azapi refuses any other. To use a newer gateway_api_version, upgrade azapi or set
this to false, and ARM validates the body on the PUT instead. The machine associations are
azapi_update_resource and azapi_resource_action, which azapi does not validate.
DESC
  type        = bool
  default     = true
  nullable    = false
}

variable "settings_api_version" {
  description = "api-version for Microsoft.HybridCompute/settings, the machines' settings resources that hold the association. Defaults to 2026-09-01, the same as the gateway, for the same reasons."
  type        = string
  default     = "2026-09-01"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}(-preview)?$", var.settings_api_version))
    error_message = "settings_api_version must be an api-version such as 2026-09-01 or 2026-06-16-preview."
  }
}

variable "tags" {
  description = "Tags applied to the gateway. A machine's settings resource takes no tags."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "timeouts" {
  description = "Timeouts for every azapi resource the module manages, as durations such as \"30m\". Unset keys keep azapi's defaults (30 minutes). Microsoft says a gateway generally takes about 10 minutes to create and up to 5 to delete."
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for t in [var.timeouts.create, var.timeouts.read, var.timeouts.update, var.timeouts.delete] :
      t == null || can(regex("^([0-9]+(\\.[0-9]+)?(ns|us|ms|s|m|h))+$", t))
    ])
    error_message = "timeouts values must be durations such as \"30m\", \"1h\" or \"1h30m\"."
  }
}
